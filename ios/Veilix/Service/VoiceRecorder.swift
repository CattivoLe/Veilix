//
//  VoiceRecorder.swift
//  Veilix
//
//  Records a voice note with the system AAC encoder. AVAudioRecorder can only
//  write to a file, so the recording lives in a protected temp folder for as
//  long as it takes to read it back, and is deleted right after (or on the
//  next launch, if the app dies in between). Every way a recording ends —
//  the Stop button, the length limit, an interruption, the app leaving the
//  screen — goes through the delegate and hands back the packed bytes.
//

import AVFoundation
import Combine
import Foundation

@MainActor
final class VoiceRecorder: NSObject, ObservableObject {
    nonisolated struct Recording: Equatable, Sendable {
        let data: Data
        let duration: TimeInterval
    }

    nonisolated enum Permission { case granted, denied, undetermined }

    nonisolated enum Failure: Error { case couldNotStart, unreadable }

    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    /// Input level, 0…1.
    @Published private(set) var level: Double = 0

    /// Called once per recording, on the main actor.
    var onFinish: ((Result<Recording, Failure>) -> Void)?

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var meterTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?

    // MARK: - Permission

    nonisolated static var permission: Permission {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        default: return .undetermined
        }
    }

    nonisolated static func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - Temp files

    nonisolated static var directory: URL {
        URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("veilix-recording", isDirectory: true)
    }

    /// Leftovers of a recording the app didn't live to finish.
    nonisolated static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Recording

    func start(maxSeconds: Int) throws {
        guard recorder == nil, maxSeconds > 0 else { throw Failure.couldNotStart }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            // New files inherit the folder's protection, so the recording is
            // unreadable while the device is locked.
            try FileManager.default.createDirectory(
                at: Self.directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
            let url = Self.directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: VoiceNoteBudget.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: VoiceNoteBudget.bitRate,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            guard recorder.record(forDuration: TimeInterval(maxSeconds)) else {
                try? FileManager.default.removeItem(at: url)
                throw Failure.couldNotStart
            }
            self.recorder = recorder
            fileURL = url
        } catch {
            deactivateSession()
            throw Failure.couldNotStart
        }

        elapsed = 0
        level = 0
        isRecording = true
        observeInterruptions()
        meterTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.updateMeters()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    /// Ends the recording; the result arrives through `onFinish`.
    func stop() {
        guard let recorder, recorder.isRecording else { return }
        elapsed = recorder.currentTime
        recorder.stop()
    }

    /// Stops without a result and deletes everything.
    func discard() {
        onFinish = nil
        recorder?.delegate = nil
        recorder?.stop()
        cleanUp()
    }

    private func updateMeters() {
        guard let recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        let power = Double(recorder.averagePower(forChannel: 0))
        // -50 dB and below reads as silence.
        level = max(0, min(1, (power + 50) / 50))
    }

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                AVAudioSession.InterruptionType(rawValue: raw) == .began
            else { return }
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    private func finish(successfully: Bool) {
        let url = fileURL
        let callback = onFinish
        onFinish = nil
        cleanUp(keepingFile: true)

        guard successfully, let url else {
            if let url { try? FileManager.default.removeItem(at: url) }
            callback?(.failure(.unreadable))
            return
        }
        Task {
            let recording = await Task.detached(priority: .userInitiated) { () -> Recording? in
                defer { try? FileManager.default.removeItem(at: url) }
                guard let raw = try? Data(contentsOf: url) else { return nil }
                return Self.pack(raw)
            }.value
            callback?(recording.map { .success($0) } ?? .failure(.unreadable))
        }
    }

    /// Packs the file and measures it. Falls back to the file as written when
    /// the packed one doesn't play, so a recording is never lost.
    nonisolated static func pack(_ raw: Data) -> Recording? {
        let packed = AudioNoteCompactor.compact(raw)
        for candidate in [packed, raw] where AudioNoteFormat.isAudioNote(candidate) {
            if let player = try? AVAudioPlayer(data: candidate, fileTypeHint: AVFileType.m4a.rawValue),
               player.duration > 0 {
                return Recording(data: candidate, duration: player.duration)
            }
        }
        return nil
    }

    private func cleanUp(keepingFile: Bool = false) {
        meterTask?.cancel()
        meterTask = nil
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
        if !keepingFile, let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        recorder = nil
        fileURL = nil
        isRecording = false
        level = 0
        deactivateSession()
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension VoiceRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            guard recorder === self.recorder else { return }
            self.finish(successfully: flag)
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            guard recorder === self.recorder else { return }
            self.finish(successfully: false)
        }
    }
}
