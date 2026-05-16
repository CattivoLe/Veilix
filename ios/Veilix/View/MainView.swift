//
//  MainView.swift
//  Veilix
//
//  Root screen — owns app state and orchestrates async stego operations.
//  All UI is composed from view components in `View/Components/`.
//

import SwiftUI

struct MainView: View {
    // Image inputs / outputs
    @State private var selectedImage: UIImage?
    @State private var encodedImage: UIImage?

    // Text I/O
    @State private var message: String = ""
    @State private var extractedMessage: String = ""
    @State private var statusMessage: String?

    // Encryption / compression settings
    @State private var encryption: EncryptionAlgorithm = .aesGCM
    @State private var compression: CompressionAlgorithm = .zlib
    @State private var password: String = ""

    // Probed metadata of the currently-selected image
    @State private var probe: SteganographyService.ProbeResult?

    // Picker sheets
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showShareSheet = false
    @State private var showExportWarning = false
    @State private var exportFileURL: URL?

    /// User preference: skip the "send as a file" reminder before sharing.
    @AppStorage("hideExportWarning") private var hideExportWarning = false

    // Loader
    @State private var isLoading = false
    @State private var loadingTitle: LocalizedStringResource = L10n.Status.processing

    // Capacity indicator
    @State private var capacityBytes: Int = 0
    @State private var usedBytes: Int = 0
    @State private var usageTask: Task<Void, Never>?

    @FocusState private var focusedField: FocusField?

    var body: some View {
        ZStack {
            AppBackground()
            content
        }
        .preferredColorScheme(.dark)
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 20) {
                ImagePickerMenu(
                    displayedImage: encodedImage ?? selectedImage,
                    onPickPhoto: { presentPicker(.photoLibrary) },
                    onTakePhoto: { presentPicker(.camera) },
                    onPickFile:  { presentPicker(.files) }
                )

                if let probe, probe.hasHiddenData {
                    HiddenDataBadge(probe: probe)
                }

                SettingsCard(
                    encryption: $encryption,
                    compression: $compression,
                    password: $password,
                    focus: $focusedField,
                    probe: probe
                )

                MessageField(message: $message, focus: $focusedField)

                if capacityBytes > 0 {
                    CapacityIndicator(
                        usedBytes: usedBytes,
                        capacityBytes: capacityBytes,
                        approxCharsRemaining: approxCharsRemaining
                    )
                }

                ActionButtons(
                    canEncode: selectedImage != nil && !message.isEmpty,
                    canDecode: probe?.hasHiddenData == true,
                    decryptDisabled: (probe?.requiresPassword ?? false) && password.isEmpty,
                    isLoading: isLoading,
                    onEncode: { Task { await encodeMessage() } },
                    onDecode: { Task { await decodeMessage() } }
                )

                if let status = statusMessage {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !extractedMessage.isEmpty {
                    ExtractedSection(text: extractedMessage)
                }

                if encodedImage != nil {
                    Button(L10n.Action.exportImage, action: exportTapped)
                        .buttonStyle(ExportActionStyle())
                }
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .overlay { LoadingOverlay(isVisible: isLoading, title: loadingTitle) }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoLibraryPicker(image: $selectedImage) { message in
                statusMessage = message
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(image: $selectedImage)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showFiles) {
            FileImagePicker(image: $selectedImage) { message in
                statusMessage = message
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = exportFileURL {
                ShareSheet(activityItems: [url])
            }
        }
        .sheet(isPresented: $showExportWarning) {
            ExportWarningSheet(
                dontShowAgain: $hideExportWarning,
                onCancel: { showExportWarning = false },
                onContinue: {
                    showExportWarning = false
                    presentShareSheet()
                }
            )
        }
        .onTapGesture { focusedField = nil }
        .onChange(of: selectedImage) { _, newImage in
            handleNewImage(newImage)
            capacityBytes = capacity(for: newImage)
        }
        .onChange(of: message) { _, _ in recomputeUsedBytes() }
        .onChange(of: compression) { _, _ in recomputeUsedBytes() }
        .onChange(of: encryption) { _, _ in recomputeUsedBytes() }
    }

    // MARK: - Capacity

    private var approxCharsRemaining: Int? {
        guard !message.isEmpty, usedBytes < capacityBytes else { return nil }
        // Average UTF-8 bytes per character in the current message — gives a
        // sense of how many MORE chars of the same kind would still fit.
        let totalChars = message.count
        let totalBytes = message.utf8.count
        let avg = max(1.0, Double(totalBytes) / Double(max(1, totalChars)))
        // Conservative: ignore compression, treat remaining body bytes as raw.
        let remainingBytes = Double(capacityBytes - usedBytes)
        return Int(remainingBytes / avg)
    }

    private nonisolated static func capacity(for image: UIImage?) -> Int {
        guard let cg = image?.cgImage else { return 0 }
        // Mirror the downscale that syncEncode applies — otherwise we'd show
        // a capacity tied to the original full-resolution image but the
        // encoder works on the resized version.
        let maxEdge = Constants.maxEncodingPixelEdge
        let longEdge = max(cg.width, cg.height)
        let scale = longEdge > maxEdge ? Double(maxEdge) / Double(longEdge) : 1.0
        let w = Int((Double(cg.width)  * scale).rounded(.down))
        let h = Int((Double(cg.height) * scale).rounded(.down))
        let rgbBits = w * h * 3
        let bodyBits = max(0, rgbBits - PayloadHeader.bitSize) * 9 / 10
        return bodyBits / 8
    }

    private func capacity(for image: UIImage?) -> Int { Self.capacity(for: image) }

    private func recomputeUsedBytes() {
        usageTask?.cancel()
        let msg = message
        let comp = compression
        let enc = encryption
        usageTask = Task.detached(priority: .userInitiated) {
            guard !msg.isEmpty else {
                await MainActor.run { usedBytes = 0 }
                return
            }
            let raw = Data(msg.utf8)
            let compressed = (try? CompressionService.compress(raw, using: comp)) ?? raw
            // AEAD tag overhead (AES-GCM and ChaChaPoly both use 16-byte tags).
            let overhead = enc.requiresPassword ? 16 : 0
            let total = compressed.count + overhead
            guard !Task.isCancelled else { return }
            await MainActor.run { usedBytes = total }
        }
    }

    // MARK: - Export

    private func exportTapped() {
        focusedField = nil
        if hideExportWarning {
            presentShareSheet()
        } else {
            showExportWarning = true
        }
    }

    /// Writes the encoded image as PNG to a stable temp URL and shows the
    /// system share sheet. We share a `.png` file URL (not a UIImage) so the
    /// system can't silently re-encode to JPEG along the way — JPEG would
    /// destroy the LSB-embedded payload.
    private func presentShareSheet() {
        guard let image = encodedImage,
              let data = image.pngData() else { return }
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("veilix-export.png")
        try? data.write(to: url, options: .atomic)
        exportFileURL = url
        showShareSheet = true
    }

    // MARK: - Picker presentation

    private enum PickerKind { case photoLibrary, camera, files }

    private func presentPicker(_ kind: PickerKind) {
        focusedField = nil
        switch kind {
        case .photoLibrary: showPhotoPicker = true
        case .camera:       showCamera = true
        case .files:        showFiles = true
        }
    }

    // MARK: - Actions

    private func handleNewImage(_ image: UIImage?) {
        encodedImage = nil
        extractedMessage = ""
        statusMessage = nil
        probe = nil
        guard let image else { return }

        Task {
            loadingTitle = L10n.Status.analyzingImage
            isLoading = true
            let result = await SteganographyService.probe(image)
            isLoading = false
            probe = result
            if result.hasHiddenData, let enc = result.encryption, enc.requiresPassword {
                statusMessage = String(localized: L10n.Status.enterPassword)
            }
        }
    }

    private func encodeMessage() async {
        guard let image = selectedImage else { return }
        focusedField = nil
        statusMessage = nil

        let options = StegoOptions(
            encryption: encryption,
            compression: compression,
            password: password
        )

        loadingTitle = L10n.Status.embeddingData
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await SteganographyService.encode(
                message: message,
                into: image,
                options: options
            )
            encodedImage = result
            message = ""
            statusMessage = String(localized: L10n.Status.doneEmbedded)
            probe = await SteganographyService.probe(result)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func decodeMessage() async {
        guard let image = encodedImage ?? selectedImage else { return }
        focusedField = nil
        statusMessage = nil
        extractedMessage = ""

        loadingTitle = L10n.Status.extractingData
        isLoading = true
        defer { isLoading = false }

        do {
            let text = try await SteganographyService.decode(from: image, password: password)
            extractedMessage = text
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}

#Preview {
    MainView()
}
