//
//  ShareDecryptView.swift
//  VeilixShare
//

import SwiftUI

struct ShareDecryptView: View {
    let provider: NSItemProvider?
    let onClose: () -> Void

    @StateObject private var model: ShareDecryptModel
    @StateObject private var contacts: ContactStore
    @FocusState private var focus: FocusField?
    @State private var isPasswordVisible = false

    init(provider: NSItemProvider?, onClose: @escaping () -> Void) {
        self.provider = provider
        self.onClose = onClose
        let model = ShareDecryptModel()
        _model = StateObject(wrappedValue: model)
        _contacts = StateObject(wrappedValue: model.contacts)
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: DS.Spacing.cardGap) {
                    content
                }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, DS.Spacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .dsTopBar { header }

            LoadingOverlay(isVisible: model.isWorking, title: L10n.Status.extractingData)

            if !model.isHostActive {
                PrivacyCover()
            }
        }
        .environment(\.isPrivacyCovered, !model.isHostActive)
        .onAppear { model.load(from: provider) }
        .onReceive(NotificationCenter.default.publisher(for: .NSExtensionHostWillResignActive)) { _ in
            model.hostWillResignActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSExtensionHostDidEnterBackground)) { _ in
            model.hostDidEnterBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSExtensionHostDidBecomeActive)) { _ in
            model.hostDidBecomeActive()
        }
        .sheet(item: $model.exportURL, onDismiss: model.finishExport) { file in
            DocumentExporter(url: file.url, onFinish: model.finishExport)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        ZStack {
            Text(verbatim: "Veilix")
                .font(DS.Typography.screenTitle)
                .foregroundStyle(DS.Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Spacer()
                Button(L10n.Share.close, action: onClose)
                    .buttonStyle(TertiaryActionStyle())
            }
        }
        .frame(height: 44)
        .padding(.horizontal, DS.Spacing.xs)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .tint(DS.Palette.accent)
                .padding(.top, 40)
        case .failed(let message):
            StatusBannerView(banner: .error(message))
        case .ready(let picked, let probe):
            VStack(spacing: DS.Spacing.s) {
                preview(of: picked.image, hasHiddenData: probe.hasHiddenData)
                if probe.hasHiddenData {
                    HiddenDataSummary(probe: probe)
                }
            }
            if !probe.hasHiddenData, !picked.format.canCarryData, let name = picked.format.lossyName {
                lossyExplanation(format: name)
            } else {
                decryptControls(probe: probe)
            }
        case .lossy(let image, let format):
            if let image {
                preview(of: image, hasHiddenData: false)
            }
            lossyExplanation(format: format)
        }
    }

    /// Why there is nothing to decrypt, and what can be done with the photo.
    @ViewBuilder
    private func lossyExplanation(format: String) -> some View {
        StatusBannerView(banner: .info(L10n.Share.cannotCarryData(format)))
        Text(L10n.Share.cleanHint)
            .font(.caption)
            .foregroundStyle(DS.Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.xs)
    }

    private func preview(of image: UIImage, hasHiddenData: Bool) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: DS.Size.carrierImage)
            .clipShape(RoundedRectangle.dsCard)
            .overlay(RoundedRectangle.dsCard.strokeBorder(DS.Palette.surfaceStroke, lineWidth: 1))
            .overlay(alignment: .bottomLeading) {
                if hasHiddenData {
                    HiddenDataTag().padding(DS.Spacing.m)
                }
            }
    }

    @ViewBuilder
    private func decryptControls(probe: SteganographyService.ProbeResult) -> some View {
        // An image without a readable marker may be a protected one, and only a
        // password can tell.
        let needsPassword = !probe.hasHiddenData || probe.requiresPassword

        let usesContact = needsPassword && !probe.hasMarker && model.secretMode == .contact

        if needsPassword {
            if probe.hasMarker {
                PasswordCard(
                    password: $model.password,
                    isVisible: $isPasswordVisible,
                    focus: $focus,
                    isChoosingPassword: false
                )
            } else {
                SecretCard(
                    mode: $model.secretMode,
                    password: $model.password,
                    isPasswordVisible: $isPasswordVisible,
                    focus: $focus,
                    isChoosingPassword: false
                )
            }
        }

        if usesContact, contacts.phase == .needsPassword {
            ContactsPasswordPrompt(store: contacts) { _ in
                Task { await model.decryptFromContact() }
            }
        } else {
            Button(L10n.Action.decrypt) {
                focus = nil
                Task { usesContact ? await model.decryptFromContact() : await model.decrypt() }
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(model.isWorking || (needsPassword && !usesContact && model.password.isEmpty))
        }

        if let banner = model.banner {
            StatusBannerView(banner: banner)
        }

        if model.payload != nil, let sender = model.payloadFrom {
            Label { Text(sender) } icon: { Image(systemName: Icons.contact) }
                .font(DS.Typography.cardTitle)
                .foregroundStyle(DS.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        switch model.payload {
        case .text(let text)?:
            ExtractedSection(text: text) { model.payload = nil }
        case .file(let name, let data)?:
            ExtractedFileSection(
                name: name,
                data: data,
                previewMaxEdge: ImagePreviewDecoder.extensionMaxEdge,
                onSave: { model.prepareExport(name: name, data: data) },
                onClear: { model.payload = nil }
            )
        case nil:
            EmptyView()
        }
    }
}

/// System "save to Files" screen. Copies the file, so the original can be
/// deleted as soon as the screen closes.
private struct DocumentExporter: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onFinish()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish()
        }
    }
}
