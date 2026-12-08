//
//  ShareDecryptView.swift
//  VeilixShare
//

import SwiftUI

struct ShareDecryptView: View {
    let provider: NSItemProvider?
    let onClose: () -> Void

    @StateObject private var model = ShareDecryptModel()
    @FocusState private var focus: FocusField?
    @State private var isPasswordVisible = false

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 20) {
                    header
                    content
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)

            LoadingOverlay(isVisible: model.isWorking, title: L10n.Status.extractingData)

            if !model.isHostActive {
                PrivacyCover()
            }
        }
        .preferredColorScheme(.dark)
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
        HStack {
            Text(verbatim: "Veilix")
                .font(.headline)
                .foregroundStyle(BrandColors.textPrimary)
            Spacer()
            Button(L10n.Share.close, action: onClose)
                .foregroundStyle(BrandColors.cyan)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .padding(.top, 40)
        case .failed(let message):
            StatusBannerView(banner: .error(message))
        case .ready(let picked, let probe):
            preview(of: picked.image)
            if probe.hasHiddenData {
                HiddenDataBadge(probe: probe)
            }
            if !probe.hasHiddenData, !picked.format.canCarryData, let name = picked.format.lossyName {
                StatusBannerView(banner: .info(L10n.Status.cannotCarryData(name)))
            } else {
                decryptControls(probe: probe)
            }
        }
    }

    private func preview(of image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: Constants.imageHeight)
            .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
    }

    @ViewBuilder
    private func decryptControls(probe: SteganographyService.ProbeResult) -> some View {
        // An image without a readable marker may be a protected one, and only a
        // password can tell.
        let needsPassword = !probe.hasHiddenData || probe.requiresPassword

        if needsPassword {
            PasswordField(
                password: $model.password,
                isVisible: $isPasswordVisible,
                focus: $focus,
                showStrengthMeter: false
            )
        }

        Button(L10n.Action.decrypt) {
            focus = nil
            Task { await model.decrypt() }
        }
        .buttonStyle(SecondaryActionStyle())
        .disabled(model.isWorking || (needsPassword && model.password.isEmpty))
        .opacity(model.isWorking || (needsPassword && model.password.isEmpty) ? 0.55 : 1)

        if let banner = model.banner {
            StatusBannerView(banner: banner)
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
