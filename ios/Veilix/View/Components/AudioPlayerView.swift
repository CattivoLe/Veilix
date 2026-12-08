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
        HStack(spacing: 12) {
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? Icons.pause : Icons.play)
                    .font(.title3)
                    .foregroundStyle(BrandColors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(BrandColors.violet, in: Circle())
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
                .tint(BrandColors.cyan)

                HStack {
                    Text(verbatim: VoiceNoteBudget.formatted(shownTime))
                    Spacer()
                    Text(verbatim: VoiceNoteBudget.formatted(player.duration.rounded()))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(BrandColors.textSecondary)
            }
        }
        .padding(12)
        .background(BrandColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
        .onDisappear { player.pause() }
    }
}
