//
//  ExtractedFileSection.swift
//  Veilix
//
//  Result UI for files decoded out of an image. Mirrors `ExtractedSection`
//  (text) — same header layout, Save + Clear buttons, but shows a file
//  preview card with name + size instead of selectable text. An image file
//  also gets a preview that opens full screen, a voice note a player.
//

import SwiftUI

struct ExtractedFileSection: View {
    let name: String
    let data: Data
    /// Long edge of the decoded preview; smaller in the share extension.
    let previewMaxEdge: Int
    let onSave: () -> Void
    let onClear: () -> Void

    @State private var preview: UIImage?
    @State private var audioPlayer: AudioNotePlayer?
    @State private var showFullScreen = false

    private var size: Int { data.count }

    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(spacing: DS.Spacing.xs) {
                CardLabel(text: String(localized: L10n.Result.label), systemImage: Icons.hiddenData)

                Spacer()

                Button(action: onClear) {
                    Image(systemName: Icons.clear)
                        .foregroundStyle(DS.Palette.textSecondary)
                        .frame(width: DS.Size.iconButton, height: DS.Size.iconButton)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Action.clearResult))
            }

            if let preview {
                Button { showFullScreen = true } label: {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 280)
                        .clipShape(RoundedRectangle.dsField)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Photo.open))
            }

            if let audioPlayer {
                AudioPlayerView(player: audioPlayer)
            }

            HStack(spacing: DS.Spacing.m) {
                Image(systemName: audioPlayer == nil ? "doc.fill" : Icons.voiceNote)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DS.Palette.accent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle.dsThumbnail.fill(DS.Palette.chip))

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DS.Palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(Self.formatter.string(fromByteCount: Int64(size)))
                        .font(.caption)
                        .foregroundStyle(DS.Palette.textSecondary)
                }

                Spacer()
            }
            .padding(DS.Spacing.m)
            .dsField()

            Button(L10n.Action.saveFile, action: onSave)
                .buttonStyle(SecondaryActionStyle())
        }
        .dsCard()
        .task(id: data) {
            preview = nil
            audioPlayer?.stop()
            audioPlayer = nil
            let data = data
            let maxEdge = previewMaxEdge
            let (decoded, isAudio) = await Task.detached(priority: .userInitiated) {
                (ImagePreviewDecoder.thumbnail(of: data, maxEdge: maxEdge), AudioNoteFormat.isAudioNote(data))
            }.value
            guard !Task.isCancelled else { return }
            preview = decoded.map(UIImage.init(cgImage:))
            // The type comes from the bytes; the player still has to accept
            // them, or the file is shown as a plain file.
            if isAudio {
                audioPlayer = AudioNotePlayer(data: data)
            }
        }
        .onDisappear { audioPlayer?.stop() }
        .fullScreenCover(isPresented: $showFullScreen) {
            if let preview {
                ImagePreviewScreen(image: preview) { showFullScreen = false }
            }
        }
    }
}
