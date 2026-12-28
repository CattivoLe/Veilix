//
//  VoiceNoteSheet.swift
//  Veilix
//
//  Records a voice note that fits the carrier. Before recording it shows how
//  long a note can be (and, with a password, how long it stays hard to
//  detect); while recording, a timer, the input level and a fill bar with the
//  detectability mark; afterwards, playback, size and the share of capacity.
//

import Combine
import SwiftUI

@MainActor
final class VoiceNoteModel: ObservableObject, Identifiable {
    enum Phase: Equatable {
        case ready
        case recording
        case processing
        case recorded(VoiceRecorder.Recording)
    }

    let id = UUID()
    /// Body bytes the carrier can hold; 0 when no carrier is chosen yet.
    let capacityBytes: Int
    let requiresPassword: Bool
    let maxSeconds: Int
    let quietSeconds: Int?

    @Published private(set) var phase: Phase
    @Published private(set) var player: AudioNotePlayer?
    @Published private(set) var message: LocalizedStringResource?

    let recorder = VoiceRecorder()

    init(capacityBytes: Int, requiresPassword: Bool, existing: VoiceRecorder.Recording? = nil) {
        self.capacityBytes = capacityBytes
        self.requiresPassword = requiresPassword
        maxSeconds = VoiceNoteBudget.maxSeconds(capacityBytes: capacityBytes, requiresPassword: requiresPassword)
        quietSeconds = VoiceNoteBudget.quietSeconds(capacityBytes: capacityBytes, requiresPassword: requiresPassword)
        phase = .ready
        if let existing { show(existing) }
    }

    var canRecord: Bool { maxSeconds > 0 }

    var recording: VoiceRecorder.Recording? {
        if case .recorded(let recording) = phase { return recording }
        return nil
    }

    /// What the note would take in the carrier, as `CapacityIndicator` counts it.
    var usedBytes: Int? {
        recording.map { VoiceNoteBudget.usedBytes(dataCount: $0.data.count, requiresPassword: requiresPassword) }
    }

    var fits: Bool {
        guard let usedBytes else { return false }
        return capacityBytes == 0 || usedBytes <= capacityBytes
    }

    var canAttach: Bool { recording != nil && fits }

    func start() {
        guard canRecord, phase == .ready else { return }
        message = nil
        recorder.onFinish = { [weak self] result in self?.finished(result) }
        do {
            try recorder.start(maxSeconds: maxSeconds)
            phase = .recording
        } catch {
            message = L10n.Voice.recordingFailed
        }
    }

    func stop() {
        guard phase == .recording else { return }
        phase = .processing
        recorder.stop()
    }

    /// Discards the take and goes back to the start.
    func rerecord() {
        player?.stop()
        player = nil
        message = nil
        phase = .ready
    }

    /// Closing the sheet: nothing of an unfinished take survives.
    func cancel() {
        recorder.discard()
        player?.stop()
        player = nil
    }

    private func finished(_ result: Result<VoiceRecorder.Recording, VoiceRecorder.Failure>) {
        switch result {
        case .success(let recording) where recording.duration >= VoiceNoteBudget.minDuration:
            show(recording)
        case .success:
            message = L10n.Voice.tooShort
            phase = .ready
        case .failure:
            message = L10n.Voice.recordingFailed
            phase = .ready
        }
    }

    private func show(_ recording: VoiceRecorder.Recording) {
        player = AudioNotePlayer(data: recording.data)
        phase = .recorded(recording)
    }
}

struct VoiceNoteSheet: View {
    @ObservedObject var model: VoiceNoteModel
    let onCancel: () -> Void
    let onAttach: (VoiceRecorder.Recording) -> Void

    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    switch model.phase {
                    case .ready:
                        readyContent
                    case .recording, .processing:
                        RecordingPanel(
                            recorder: model.recorder,
                            maxSeconds: model.maxSeconds,
                            quietSeconds: model.quietSeconds,
                            isProcessing: model.phase == .processing,
                            onStop: model.stop
                        )
                    case .recorded(let recording):
                        recordedContent(recording)
                    }

                    if let message = model.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DS.Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(DS.Spacing.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(AppBackground())
            .navigationTitle(Text(L10n.Voice.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Icons keep the toolbar narrow so long titles (ru, sr)
                    // fit; the text stays as the VoiceOver label.
                    Button(action: onCancel) {
                        Label(L10n.Export.cancel, systemImage: Icons.close)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let recording = model.recording { onAttach(recording) }
                    } label: {
                        Label(L10n.Photo.confirm, systemImage: Icons.confirm)
                    }
                    .disabled(!model.canAttach)
                }
            }
        }
        .tint(DS.Palette.accent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .dsSheetBackground()
        .interactiveDismissDisabled(model.phase == .recording || model.phase == .processing)
    }

    // MARK: - Phases

    private var readyContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            budget

            Button(action: model.start) {
                Label {
                    Text(L10n.Voice.start)
                } icon: {
                    Image(systemName: Icons.voiceRecord)
                }
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(!model.canRecord)
        }
    }

    @ViewBuilder
    private var budget: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.capacityBytes == 0 {
                Text(L10n.Voice.upTo(VoiceNoteBudget.formatted(TimeInterval(model.maxSeconds))))
                    .font(DS.Typography.sheetTitle)
                    .foregroundStyle(DS.Palette.textPrimary)
                Text(L10n.Voice.noCarrierHint)
                    .font(.footnote)
                    .foregroundStyle(DS.Palette.textSecondary)
            } else if !model.canRecord {
                Text(L10n.Photo.doesNotFit)
                    .font(DS.Typography.sheetTitle)
                    .foregroundStyle(DS.Palette.danger)
            } else {
                Text(L10n.Voice.fitsUpTo(VoiceNoteBudget.formatted(TimeInterval(model.maxSeconds))))
                    .font(DS.Typography.sheetTitle)
                    .foregroundStyle(DS.Palette.textPrimary)
                if let quiet = model.quietSeconds {
                    Text(L10n.Voice.quietUpTo(VoiceNoteBudget.formatted(TimeInterval(quiet))))
                        .font(.callout)
                        .foregroundStyle(DS.Palette.warning)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func recordedContent(_ recording: VoiceRecorder.Recording) -> some View {
        if let player = model.player {
            AudioPlayerView(player: player)
        }

        summary(recording)

        Button(L10n.Voice.rerecord, action: model.rerecord)
            .buttonStyle(SecondaryActionStyle())
    }

    @ViewBuilder
    private func summary(_ recording: VoiceRecorder.Recording) -> some View {
        let size = Self.byteFormatter.string(fromByteCount: Int64(recording.data.count))
        if model.capacityBytes > 0, let used = model.usedBytes {
            let ratio = Double(used) / Double(model.capacityBytes)
            if ratio > 1 {
                HStack {
                    Text(verbatim: size)
                    Text(verbatim: "·")
                    Text(L10n.Photo.doesNotFit).fontWeight(.semibold)
                }
                .font(.callout)
                .foregroundStyle(DS.Palette.danger)
            } else {
                let percent = max(1, Int((ratio * 100).rounded(.up)))
                let detectable = model.requiresPassword && ratio > Constants.detectableFillRatio
                Text(L10n.Photo.sizeWithShare(size, percent))
                    .font(.callout)
                    .foregroundStyle(detectable ? DS.Palette.warning : DS.Palette.textPrimary)
            }
        } else {
            Text(verbatim: size)
                .font(.callout)
                .foregroundStyle(DS.Palette.textPrimary)
        }
    }
}

/// Live part of the sheet, observing the recorder directly so the timer and
/// level don't redraw the whole sheet.
private struct RecordingPanel: View {
    @ObservedObject var recorder: VoiceRecorder
    let maxSeconds: Int
    let quietSeconds: Int?
    let isProcessing: Bool
    let onStop: () -> Void

    private var isPastQuiet: Bool {
        guard let quietSeconds else { return false }
        return recorder.elapsed > TimeInterval(quietSeconds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: VoiceNoteBudget.formatted(recorder.elapsed))
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isPastQuiet ? DS.Palette.warning : DS.Palette.textPrimary)
                Text(verbatim: "/ \(VoiceNoteBudget.formatted(TimeInterval(maxSeconds)))")
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(DS.Palette.textSecondary)
                Spacer()
            }

            levelMeter
            fillBar

            if quietSeconds != nil {
                Text(L10n.Voice.quietMark)
                    .font(.footnote)
                    .foregroundStyle(isPastQuiet ? DS.Palette.warning : DS.Palette.textSecondary)
            }

            Button(action: onStop) {
                Label {
                    Text(L10n.Voice.stop)
                } icon: {
                    if isProcessing {
                        ProgressView().tint(DS.Palette.onAccent)
                    } else {
                        Image(systemName: Icons.stop)
                    }
                }
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(isProcessing)
        }
    }

    private var levelMeter: some View {
        GeometryReader { geo in
            Capsule()
                .fill(DS.Palette.accent)
                .frame(width: max(6, geo.size.width * recorder.level))
                .animation(.linear(duration: 0.1), value: recorder.level)
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private var fillBar: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let fraction = min(1, recorder.elapsed / Double(max(1, maxSeconds)))
            ZStack(alignment: .leading) {
                Capsule().fill(DS.Palette.track)
                Capsule()
                    .fill(isPastQuiet ? DS.Palette.warning : DS.Palette.accent)
                    .frame(width: width * fraction)
                if let quietSeconds {
                    Rectangle()
                        .fill(DS.Palette.warning)
                        .frame(width: 2, height: 16)
                        .offset(x: width * min(1, Double(quietSeconds) / Double(max(1, maxSeconds))) - 1)
                }
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}
