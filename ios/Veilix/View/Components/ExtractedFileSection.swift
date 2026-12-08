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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.Result.label)
                    .font(.headline)
                    .foregroundStyle(BrandColors.textPrimary)

                Spacer()

                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(BrandColors.textSecondary)
                        .frame(width: 28, height: 28)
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
                        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.Photo.open))
            }

            if let audioPlayer {
                AudioPlayerView(player: audioPlayer)
            }

            HStack(spacing: 12) {
                Image(systemName: audioPlayer == nil ? "doc.fill" : Icons.voiceNote)
                    .font(.title)
                    .foregroundStyle(BrandColors.cyan)
                    .frame(width: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BrandColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(Self.formatter.string(fromByteCount: Int64(size)))
                        .font(.caption)
                        .foregroundStyle(BrandColors.textSecondary)
                }

                Spacer()
            }
            .padding(14)
            .background(BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))

            Button(L10n.Action.saveFile, action: onSave)
                .buttonStyle(ExportActionStyle())
        }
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
