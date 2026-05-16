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

    // Loader
    @State private var isLoading = false
    @State private var loadingTitle: LocalizedStringResource = L10n.Status.processing

    @FocusState private var focusedField: FocusField?

    var body: some View {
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
                    Button(L10n.Action.exportImage) {
                        focusedField = nil
                        showShareSheet = true
                    }
                }
            }
            .padding()
        }
        .overlay { LoadingOverlay(isVisible: isLoading, title: loadingTitle) }
        .sheet(isPresented: $showPhotoPicker) {
            ImagePicker(image: $selectedImage, sourceType: .photoLibrary)
        }
        .sheet(isPresented: $showCamera) {
            ImagePicker(image: $selectedImage, sourceType: .camera)
        }
        .sheet(isPresented: $showFiles) {
            FileImagePicker(image: $selectedImage) { message in
                statusMessage = message
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let image = encodedImage {
                ShareSheet(activityItems: [image])
            }
        }
        .onTapGesture { focusedField = nil }
        .onChange(of: selectedImage) { _, newImage in
            handleNewImage(newImage)
        }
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
