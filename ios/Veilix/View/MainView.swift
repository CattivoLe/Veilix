//
//  MainView.swift
//  Veilix
//
//  Root screen — owns app state and orchestrates async stego operations.
//  All UI is composed from view components in `View/Components/`.
//

import SwiftUI
import AVFoundation

struct MainView: View {
    // Image inputs / outputs
    @State private var selectedImage: UIImage?
    @State private var encodedImage: UIImage?

    // Text / attachment input
    @State private var message: String = ""
    @State private var attachedFile: AttachedFile?
    @State private var statusBanner: StatusBanner?

    // Decoded payload (text or file)
    @State private var extractedPayload: Payload?

    // Attachment importer / saver
    @State private var showAttachmentImporter = false

    struct AttachedFile: Equatable {
        let name: String
        let data: Data
    }

    // Encryption / compression settings
    @State private var encryption: EncryptionAlgorithm = .aesGCM
    @State private var compression: CompressionAlgorithm = .zlib
    @State private var password: String = ""
    @State private var settingsExpanded: Bool = true

    // Probed metadata of the currently-selected image
    @State private var probe: SteganographyService.ProbeResult?
    @State private var probeTask: Task<Void, Never>?

    // Picker sheets
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showShareSheet = false
    @State private var showExportWarning = false
    @State private var exportFileURL: URL?

    /// User preference: skip the "send as a file" reminder before sharing.
    @AppStorage("hideExportWarning") private var hideExportWarning = false

    /// First-launch onboarding flag.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    @State private var tourFrames: [TourTarget: CGRect] = [:]

    // Loader
    @State private var isLoading = false
    @State private var loadingTitle: LocalizedStringResource = L10n.Status.processing

    // Capacity indicator
    @State private var capacityBytes: Int = 0
    @State private var usedBytes: Int = 0
    @State private var usageTask: Task<Void, Never>?

    // Decode brute-force protection
    @State private var decodeFailures: Int = 0
    @State private var decodeLockedUntil: Date?

    @FocusState private var focusedField: FocusField?

    var body: some View {
        ZStack {
            AppBackground()
            content
            tourOverlay
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if !hasSeenOnboarding {
                // Wait a beat for frames to settle before showing the tour.
                Task {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    withAnimation(.easeInOut(duration: 0.25)) {
                        showOnboarding = true
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var tourOverlay: some View {
        if showOnboarding {
            OnboardingTour(frames: tourFrames) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showOnboarding = false
                    hasSeenOnboarding = true
                }
            }
            .transition(.opacity)
        }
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
                .tourTarget(.imagePicker)

                if let probe, probe.hasHiddenData {
                    HiddenDataBadge(probe: probe)
                }

                SettingsCard(
                    encryption: $encryption,
                    compression: $compression,
                    password: $password,
                    focus: $focusedField,
                    isExpanded: $settingsExpanded,
                    probe: probe
                )
                .tourTarget(.settingsCard)

                attachmentSection
                    .tourTarget(.messageField)

                if capacityBytes > 0 {
                    CapacityIndicator(
                        usedBytes: usedBytes,
                        capacityBytes: capacityBytes,
                        approxCharsRemaining: approxCharsRemaining
                    )
                }

                ActionButtons(
                    canEncode: canEncode,
                    canDecode: probe?.hasHiddenData == true,
                    encryptDisabled: encryption.requiresPassword && password.isEmpty,
                    decryptDisabled: (probe?.requiresPassword ?? false) && password.isEmpty,
                    isLoading: isLoading,
                    embedLabel: attachedFile != nil ? L10n.Action.embedFile : L10n.Action.embedText,
                    onEncode: { Task { await encodeMessage() } },
                    onDecode: { decryptTapped() }
                )
                .tourTarget(.actionButtons)

                if let banner = statusBanner {
                    StatusBannerView(banner: banner)
                }

                extractedResultView

                if encodedImage != nil {
                    Button(L10n.Action.exportImage, action: exportTapped)
                        .buttonStyle(ExportActionStyle())
                }
            }
            .padding()
        }
        .onPreferenceChange(TourFramesKey.self) { tourFrames = $0 }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .overlay { LoadingOverlay(isVisible: isLoading, title: loadingTitle) }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoLibraryPicker(image: $selectedImage) { msg in
                statusBanner = .error(text: msg)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(image: $selectedImage)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showFiles) {
            FileImagePicker(image: $selectedImage) { msg in
                statusBanner = .error(text: msg)
            }
        }
        .sheet(isPresented: $showShareSheet, onDismiss: cleanupTempExport) {
            if let url = exportFileURL {
                ShareSheet(activityItems: [url])
            }
        }
        .fileImporter(
            isPresented: $showAttachmentImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            handleAttachment(result)
        }
        .sheet(isPresented: $showExportWarning) {
            ExportWarningSheet(
                dontShowAgain: $hideExportWarning,
                onCancel: { showExportWarning = false },
                onContinue: {
                    showExportWarning = false
                    Task { await presentShareSheet() }
                }
            )
        }
        .onTapGesture { focusedField = nil }
        // Other apps invoke Veilix through the system share sheet ("Open in
        // Veilix") — iOS delivers the picked image file URL here.
        .onOpenURL { url in handleIncomingURL(url) }
        .onChange(of: selectedImage) { _, newImage in
            handleNewImage(newImage)
            capacityBytes = capacity(for: newImage)
        }
        .onChange(of: message)      { _, _ in recomputeUsedBytes() }
        .onChange(of: attachedFile) { _, _ in recomputeUsedBytes() }
        .onChange(of: compression)  { _, _ in recomputeUsedBytes() }
        .onChange(of: encryption)   { _, _ in recomputeUsedBytes() }
    }

    // MARK: - Composable views

    @ViewBuilder
    private var attachmentSection: some View {
        if let file = attachedFile {
            AttachmentRow(name: file.name, size: file.data.count) {
                attachedFile = nil
            }
        } else {
            VStack(spacing: 8) {
                MessageField(message: $message, focus: $focusedField)
                Button {
                    focusedField = nil
                    showAttachmentImporter = true
                } label: {
                    Label(L10n.Action.attachFile, systemImage: "paperclip")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(BrandColors.cyan)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var extractedResultView: some View {
        switch extractedPayload {
        case .text(let s)?:
            ExtractedSection(text: s) { extractedPayload = nil }
        case .file(let name, let data)?:
            ExtractedFileSection(
                name: name,
                size: data.count,
                onSave:  { Task { await saveExtractedFile(name: name, data: data) } },
                onClear: { extractedPayload = nil }
            )
        case nil:
            EmptyView()
        }
    }

    private var canEncode: Bool {
        guard selectedImage != nil else { return false }
        return attachedFile != nil || !message.isEmpty
    }

    private var currentPayload: Payload? {
        if let file = attachedFile { return .file(name: file.name, data: file.data) }
        if !message.isEmpty { return .text(message) }
        return nil
    }

    // MARK: - Capacity

    private var approxCharsRemaining: Int? {
        guard !message.isEmpty, usedBytes < capacityBytes else { return nil }
        let totalChars = message.count
        let totalBytes = message.utf8.count
        let avg = max(1.0, Double(totalBytes) / Double(max(1, totalChars)))
        let remainingBytes = Double(capacityBytes - usedBytes)
        return Int(remainingBytes / avg)
    }

    private nonisolated static func capacity(for image: UIImage?) -> Int {
        guard let cg = image?.cgImage else { return 0 }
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
        let payload = currentPayload
        let comp = compression
        let enc = encryption
        usageTask = Task.detached(priority: .userInitiated) {
            guard let payload, payload.rawByteCount > 0 else {
                await MainActor.run { usedBytes = 0 }
                return
            }
            // Same pipeline as the encoder: envelope → compress → +tag.
            let raw = PayloadEnvelope.encode(payload)
            let compressed = (try? CompressionService.compress(raw, using: comp)) ?? raw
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
            Task { await presentShareSheet() }
        } else {
            showExportWarning = true
        }
    }

    /// PNG-encodes the image off the main thread and shares the result as a
    /// `.png` file URL so AirDrop/Files/Mail preserve the bytes exactly. A
    /// loader is shown because pngData() on a 2048-edge image is ~50–100 ms.
    private func presentShareSheet() async {
        guard let image = encodedImage else { return }

        loadingTitle = L10n.Action.preparingExport
        isLoading = true
        defer { isLoading = false }

        let url: URL? = await Task.detached(priority: .userInitiated) { () -> URL? in
            guard let data = image.pngData() else { return nil }
            let target = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("veilix-export.png")
            do {
                try data.write(to: target, options: .atomic)
                return target
            } catch {
                return nil
            }
        }.value

        guard let url else {
            statusBanner = .error(L10n.Error.pngExportFailed)
            return
        }
        exportFileURL = url
        showShareSheet = true
    }

    private func cleanupTempExport() {
        guard let url = exportFileURL else { return }
        try? FileManager.default.removeItem(at: url)
        exportFileURL = nil
    }

    // MARK: - Open-in / share sheet entry point

    /// Invoked when another app sends an image to Veilix via the system share
    /// sheet ("Open in Veilix" / "Copy to Veilix"). The file URL is
    /// security-scoped — we must wrap access in
    /// `startAccessingSecurityScopedResource`. We read the bytes off-main and
    /// only push the resulting UIImage to state, which triggers the normal
    /// probe / setup pipeline through `handleNewImage`.
    private func handleIncomingURL(_ url: URL) {
        focusedField = nil
        loadingTitle = L10n.Status.openingImage
        isLoading = true

        Task.detached(priority: .userInitiated) {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }

            let image: UIImage? = (try? Data(contentsOf: url)).flatMap(UIImage.init(data:))

            await MainActor.run {
                isLoading = false
                if let image {
                    selectedImage = image
                } else {
                    statusBanner = .error(L10n.Error.imageDecodeFailed)
                }
            }
        }
    }

    // MARK: - Attachments

    private func handleAttachment(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let name = url.lastPathComponent
                    await MainActor.run {
                        attachedFile = AttachedFile(name: name, data: data)
                        // Picking a file replaces any in-progress text input.
                        message = ""
                        statusBanner = nil
                    }
                } catch {
                    let msg = error.localizedDescription
                    await MainActor.run { statusBanner = .error(text: msg) }
                }
            }
        case .failure(let error):
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    /// Writes the decoded file to a temp URL using its original name and
    /// surfaces the share sheet so the user can "Save to Files" or share
    /// elsewhere. Reuses the same plumbing as PNG export.
    private func saveExtractedFile(name: String, data: Data) async {
        loadingTitle = L10n.Action.preparingExport
        isLoading = true
        defer { isLoading = false }

        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(name.isEmpty ? "veilix-payload" : name)
        do {
            try data.write(to: url, options: .atomic)
            exportFileURL = url
            showShareSheet = true
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    // MARK: - Picker presentation

    private enum PickerKind { case photoLibrary, camera, files }

    private func presentPicker(_ kind: PickerKind) {
        focusedField = nil
        switch kind {
        case .photoLibrary: showPhotoPicker = true
        case .camera:       presentCamera()
        case .files:        showFiles = true
        }
    }

    private func presentCamera() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized, .notDetermined:
            showCamera = true
        case .denied, .restricted:
            statusBanner = .error(L10n.Error.cameraPermissionDenied)
        @unknown default:
            showCamera = true
        }
    }

    // MARK: - Actions

    private func handleNewImage(_ image: UIImage?) {
        // Reset everything tied to the previous image.
        encodedImage = nil
        extractedPayload = nil
        statusBanner = nil
        probe = nil
        decodeFailures = 0
        decodeLockedUntil = nil
        probeTask?.cancel()
        guard let image else { return }

        probeTask = Task {
            loadingTitle = L10n.Status.analyzingImage
            isLoading = true
            let result = await SteganographyService.probe(image)
            guard !Task.isCancelled else { return }
            isLoading = false
            probe = result
            if result.hasHiddenData, let enc = result.encryption, enc.requiresPassword {
                statusBanner = .info(L10n.Status.enterPassword)
            }
        }
    }

    private func encodeMessage() async {
        guard let image = selectedImage, let payload = currentPayload else { return }
        focusedField = nil
        statusBanner = nil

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
                payload: payload,
                into: image,
                options: options
            )
            encodedImage = result
            message = ""
            attachedFile = nil
            statusBanner = .success(L10n.Status.doneEmbedded)
            probe = await SteganographyService.probe(result)
            withAnimation(.snappy(duration: 0.2)) {
                settingsExpanded = false
            }
        } catch let error as StegoError {
            statusBanner = .error(text: error.localizedDescription)
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    // MARK: - Decode + backoff

    private func decryptTapped() {
        focusedField = nil
        if let until = decodeLockedUntil, until > Date() {
            let seconds = max(1, Int(until.timeIntervalSinceNow.rounded(.up)))
            statusBanner = .error(L10n.Error.decodeLockedOut(Self.formatLockDuration(seconds)))
            return
        }
        Task { await decodeMessage() }
    }

    /// "42s", "1m", "1m 30s", "10m" — compact human-friendly lock countdown.
    private static func formatLockDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let m = seconds / 60
        let s = seconds % 60
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    }

    private func decodeMessage() async {
        guard let image = encodedImage ?? selectedImage else { return }
        statusBanner = nil
        extractedPayload = nil

        loadingTitle = L10n.Status.extractingData
        isLoading = true
        defer { isLoading = false }

        do {
            let payload = try await SteganographyService.decode(from: image, password: password)
            extractedPayload = payload
            decodeFailures = 0
            decodeLockedUntil = nil
        } catch StegoError.noHiddenData {
            statusBanner = .info(L10n.Error.noHiddenData)
        } catch StegoError.wrongPasswordOrCorrupted {
            applyDecodeFailure()
            statusBanner = .error(L10n.Error.wrongPassword)
        } catch let error as StegoError {
            statusBanner = .error(text: error.localizedDescription)
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    private func applyDecodeFailure() {
        decodeFailures += 1
        // Backoff indexed by failure count:
        //   1st: 0s   (two typos are forgiven)
        //   2nd: 0s
        //   3rd: 30s  — first real lockout
        //   4th: 1 min
        //   5th+: 10 min (capped)
        let delays: [TimeInterval] = [0, 0, 0, 30, 60, 600]
        let delay = delays[min(decodeFailures, delays.count - 1)]
        decodeLockedUntil = delay > 0 ? Date().addingTimeInterval(delay) : nil
    }
}

#Preview {
    MainView()
}
