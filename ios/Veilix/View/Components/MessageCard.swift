//
//  MessageCard.swift
//  Veilix
//
//  The "Message" card: the text field (or the staged attachment), capsule
//  chips to attach a file, a photo or a voice note, and the carrier's fill
//  level in the footer.
//

import SwiftUI

struct MessageCard<Content: View, Footer: View>: View {
    /// The chips are hidden while an attachment is staged.
    let showsChips: Bool
    let onAttachFile: () -> Void
    let onAttachPhoto: () -> Void
    let onRecordVoice: () -> Void
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            CardLabel(text: String(localized: L10n.Message.title))

            content()

            if showsChips {
                AttachChips(
                    onAttachFile: onAttachFile,
                    onAttachPhoto: onAttachPhoto,
                    onRecordVoice: onRecordVoice
                )
            }

            footer()
        }
        .dsCard()
    }
}

/// "File · Photo · Voice" in one line. VoiceOver reads the longer labels.
struct AttachChips: View {
    let onAttachFile: () -> Void
    let onAttachPhoto: () -> Void
    let onRecordVoice: () -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            chip(L10n.Message.file, Icons.attachment, a11y: L10n.Action.attachFile, action: onAttachFile)
            chip(L10n.Message.photo, Icons.photoAttachment, a11y: L10n.Photo.attach, action: onAttachPhoto)
            chip(L10n.Message.voice, Icons.voiceRecord, a11y: L10n.Voice.record, action: onRecordVoice)
            Spacer(minLength: 0)
        }
    }

    private func chip(
        _ title: LocalizedStringResource,
        _ icon: String,
        a11y: LocalizedStringResource,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .imageScale(.small)
                Text(title)
                    .fixedSize()
            }
        }
        .buttonStyle(ChipStyle())
        .accessibilityLabel(Text(a11y))
    }
}

#Preview {
    MessageCard(
        showsChips: true,
        onAttachFile: {}, onAttachPhoto: {}, onRecordVoice: {}
    ) {
        Text(verbatim: "Field")
    } footer: {
        CapacityIndicator(usedBytes: 100, capacityBytes: 1000, approxCharsRemaining: 900)
    }
    .padding()
    .background(AppBackground())
}
