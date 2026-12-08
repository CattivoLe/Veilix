//
//  AudioPlayerView.swift
//  Veilix
//
//  Play/pause, a scrubber and the time of a voice note. Shared by the
//  recording sheet, extracted files and the share extension.
//

import SwiftUI

struct AudioPlayerView: View {
    @ObservedObject var player: AudioNotePlayer

    /// Position while the scrubber is being dragged; nil otherwise.
    @State private var scrubbing: TimeInterval?

    private var shownTime: TimeInterval { scrubbing ?? player.currentTime }

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? Icons.pause : Icons.play)
                    .font(.title3)
                    .foregroundStyle(DS.Palette.onAccent)
                    .frame(width: 44, height: 44)
                    .background(DS.Palette.accentGradient, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(player.isPlaying ? L10n.Voice.pause : L10n.Voice.play))

            VStack(spacing: 2) {
                Slider(
                    value: Binding(
                        get: { shownTime },
                        set: { scrubbing = $0 }
                    ),
                    in: 0...max(player.duration, 0.1)
                ) { editing in
                    if !editing, let scrubbing {
                        player.seek(to: scrubbing)
                        self.scrubbing = nil
                    }
                } label: {
                    Text(L10n.Voice.position)
                }
                .tint(DS.Palette.accent)

                HStack {
                    Text(verbatim: VoiceNoteBudget.formatted(shownTime))
                    Spacer()
                    Text(verbatim: VoiceNoteBudget.formatted(player.duration.rounded()))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(DS.Palette.textSecondary)
            }
        }
        .padding(DS.Spacing.m)
        .dsField()
        .onDisappear { player.pause() }
    }
}
