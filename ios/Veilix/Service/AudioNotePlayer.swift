//
//  AudioNotePlayer.swift
//  Veilix
//
//  Plays a voice note straight from memory: a decrypted note never touches
//  the disk. Used in the recording sheet, for extracted files and in the
//  share extension.
//

import AVFoundation
import Combine
import Foundation

@MainActor
final class AudioNotePlayer: NSObject, ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    let duration: TimeInterval

    private let player: AVAudioPlayer
    private var progressTask: Task<Void, Never>?

    /// Nil when the data isn't a voice note the system can play.
    init?(data: Data) {
        guard
            AudioNoteFormat.isAudioNote(data),
            let player = try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.m4a.rawValue),
            player.duration > 0
        else {
            return nil
        }
        self.player = player
        duration = player.duration
        super.init()
        player.delegate = self
        player.prepareToPlay()
    }

    deinit {
        progressTask?.cancel()
        player.stop()
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func play() {
        let session = AVAudioSession.sharedInstance()
        // Plays with the ring switch on silent, like a voice message should.
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        if player.currentTime >= duration { player.currentTime = 0 }
        guard player.play() else { return }
        isPlaying = true
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.currentTime = self.player.currentTime
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    func pause() {
        player.pause()
        stopProgress()
    }

    func stop() {
        player.stop()
        player.currentTime = 0
        stopProgress()
        currentTime = 0
    }

    func seek(to time: TimeInterval) {
        player.currentTime = max(0, min(duration, time))
        currentTime = player.currentTime
    }

    private func stopProgress() {
        progressTask?.cancel()
        progressTask = nil
        currentTime = player.currentTime
        guard isPlaying else { return }
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension AudioNotePlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stopProgress()
            self.currentTime = 0
        }
    }
}
