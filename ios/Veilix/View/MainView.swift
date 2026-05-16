//
//  ContentView.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI

struct MainView: View {
    @State private var selectedImage: UIImage?
    @State private var encodedImage: UIImage?

    @State private var message: String = ""
    @State private var extractedMessage: String = ""
    @State private var statusMessage: String?

    @State private var encryption: EncryptionAlgorithm = .aesGCM
    @State private var compression: CompressionAlgorithm = .zlib
    @State private var password: String = ""

    @State private var probe: SteganographyService.ProbeResult?
    @State private var isPasswordVisible = false
    @State private var didCopyPassword = false

    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showShareSheet = false

    @State private var isLoading = false
    @State private var loadingTitle = "Обработка…"

    @State private var showEncryptionInfo = false
    @State private var showCompressionInfo = false

    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case message
        case password
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                imagePicker

                if probe?.hasHiddenData == true {
                    hiddenDataBadge
                }

                settingsCard

                messageField

                actionButtons

                if let status = statusMessage {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !extractedMessage.isEmpty {
                    extractedSection
                }

                if encodedImage != nil {
                    Button("Экспортировать изображение") {
                        focusedField = nil
                        showShareSheet = true
                    }
                }
            }
            .padding()
        }
        .overlay { loadingOverlay }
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
        .onTapGesture {
            focusedField = nil
        }
        .onChange(of: selectedImage) { _, newImage in
            handleNewImage(newImage)
        }
    }

    // MARK: - Subviews

    private var imagePicker: some View {
        Menu {
            Button("Фото из галереи") {
                showPhotoPicker = true
                focusedField = nil
            }
            Button("Сделать снимок") {
                showCamera = true
                focusedField = nil
            }
            Button("Загрузить из файлов") {
                showFiles = true
                focusedField = nil
            }
        } label: {
            Group {
                if let image = encodedImage ?? selectedImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: Constants.imageHeight)
                        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
                } else {
                    RoundedRectangle(cornerRadius: Constants.cornerRadius)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: Constants.imageHeight)
                        .overlay(Text("Выберите изображение"))
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var hiddenDataBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.doc.fill")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Обнаружены скрытые данные")
                    .font(.subheadline.weight(.semibold))
                if let probe {
                    Text(probeDescription(probe))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding()
        .background(Color.accentColor.opacity(0.1))
        .cornerRadius(Constants.cornerRadius)
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Параметры").font(.headline)

            HStack {
                Text("Шифрование")
                infoButton(isPresented: $showEncryptionInfo) {
                    InfoPopover(
                        title: "Шифрование",
                        summary: "Защищает скрытые данные от чтения без пароля. Без него любой, кто откроет картинку в Veilix, сможет извлечь текст.",
                        items: EncryptionAlgorithm.allCases.map { ($0.displayName, $0.shortDescription) }
                    )
                }
                Spacer()
                Picker("", selection: $encryption) {
                    ForEach(EncryptionAlgorithm.allCases) { algo in
                        Text(algo.displayName).tag(algo)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Text("Сжатие")
                infoButton(isPresented: $showCompressionInfo) {
                    InfoPopover(
                        title: "Сжатие",
                        summary: "Уменьшает объём данных перед шифрованием — меньше LSB-бит используется, тем меньше заметность.",
                        items: CompressionAlgorithm.allCases.map { ($0.displayName, $0.shortDescription) }
                    )
                }
                Spacer()
                Picker("", selection: $compression) {
                    ForEach(CompressionAlgorithm.allCases) { algo in
                        Text(algo.displayName).tag(algo)
                    }
                }
                .labelsHidden()
            }

            if encryption.requiresPassword || probe?.requiresPassword == true {
                passwordField
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .cornerRadius(Constants.cornerRadius)
    }

    private var passwordField: some View {
        HStack(spacing: 8) {
            Group {
                if isPasswordVisible {
                    TextField("Пароль", text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField("Пароль", text: $password)
                }
            }
            .focused($focusedField, equals: .password)
            .textContentType(.password)

            Button {
                isPasswordVisible.toggle()
            } label: {
                Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel(isPasswordVisible ? "Скрыть пароль" : "Показать пароль")

            Button {
                UIPasteboard.general.string = password
                didCopyPassword = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    didCopyPassword = false
                }
            } label: {
                Image(systemName: didCopyPassword ? "checkmark" : "doc.on.doc")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(didCopyPassword ? .green : .secondary)
            .disabled(password.isEmpty)
            .accessibilityLabel("Скопировать пароль")
        }
        .padding(10)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(8)
    }

    private func infoButton<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        Button {
            isPresented.wrappedValue.toggle()
        } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Подробнее")
        .popover(isPresented: isPresented) {
            content()
                .presentationCompactAdaptation(.popover)
        }
    }

    private var messageField: some View {
        TextField("Введите скрытый текст", text: $message, axis: .vertical)
            .focused($focusedField, equals: .message)
            .multilineTextAlignment(.leading)
            .padding()
            .background(Color.gray.opacity(0.2))
            .cornerRadius(8)
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            if selectedImage != nil && !message.isEmpty {
                Button("Внедрить текст") {
                    focusedField = nil
                    Task { await encodeMessage() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isLoading)
            }

            if let probe, probe.hasHiddenData {
                Button("Расшифровать") {
                    focusedField = nil
                    Task { await decodeMessage() }
                }
                .buttonStyle(.bordered)
                .disabled(isLoading || (probe.requiresPassword && password.isEmpty))
            }
        }
    }

    private var extractedSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Результат:").font(.headline)
            Text(extractedMessage)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(Constants.cornerRadius)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var loadingOverlay: some View {
        if isLoading {
            ZStack {
                Color.black.opacity(0.25).ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView()
                    Text(loadingTitle).font(.subheadline)
                }
                .padding(20)
                .background(Color(.systemBackground))
                .cornerRadius(Constants.cornerRadius)
                .shadow(radius: Constants.shadowRadius)
            }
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
            loadingTitle = "Анализ изображения…"
            isLoading = true
            let result = await SteganographyService.probe(image)
            isLoading = false
            probe = result
            if result.hasHiddenData, let enc = result.encryption, enc.requiresPassword {
                statusMessage = "Введите пароль и нажмите «Расшифровать»."
            }
        }
    }

    private func encodeMessage() async {
        guard let image = selectedImage else { return }
        statusMessage = nil
        let options = StegoOptions(
            encryption: encryption,
            compression: compression,
            password: password
        )

        loadingTitle = "Внедрение данных…"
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
            statusMessage = "Готово. Данные внедрены."
            probe = await SteganographyService.probe(result)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func decodeMessage() async {
        guard let image = encodedImage ?? selectedImage else { return }
        statusMessage = nil
        extractedMessage = ""

        loadingTitle = "Извлечение данных…"
        isLoading = true
        defer { isLoading = false }

        do {
            let text = try await SteganographyService.decode(from: image, password: password)
            extractedMessage = text
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func probeDescription(_ probe: SteganographyService.ProbeResult) -> String {
        let enc = probe.encryption?.displayName ?? "—"
        let comp = probe.compression?.displayName ?? "—"
        return "\(enc) · \(comp)"
    }
}

// MARK: - Info Popover

private struct InfoPopover: View {
    let title: String
    let summary: String
    let items: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            Text(summary)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.0) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.0)
                            .font(.subheadline.weight(.semibold))
                        Text(item.1)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
    }
}

// MARK: - Preview

#Preview {
    MainView()
}
