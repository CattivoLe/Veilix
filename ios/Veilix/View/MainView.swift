//
//  MainView.swift
//  Veilix
//
//  Root screen — owns app state and orchestrates async stego operations.
//  All UI is composed from view components in `View/Components/`.
//

import SwiftUI
import AVFoundation
import StoreKit

struct MainView: View {
    // Image inputs / outputs
    @State private var selectedImage: UIImage?
    @State private var selectedImageFormat: ImageSourceFormat = .unknown
    @State private var encodedImage: UIImage?
    /// Whoever it is for has Veilix already.
    @State private var isEncodedForContact = false

    // Text / attachment input
    @State private var message: String = ""
    @State private var attachedFile: AttachedFile?
    @State private var statusBanner: StatusBanner?

    // Decoded payload (text or file)
    @State private var extractedPayload: Payload?

    // Attachment importer / saver
    @State private var showAttachmentImporter = false

    // Photo attachment: gallery picker, then the compression sheet.
    @State private var showPhotoAttachmentPicker = false
    @State private var photoCompression: PhotoCompressionModel?
    @AppStorage(AppStorageKeys.photoAttachmentMaxEdge) private var photoMaxEdge = PhotoCompressionSettings.default.maxEdge
    @AppStorage(AppStorageKeys.photoAttachmentQuality) private var photoQuality = PhotoCompressionSettings.default.quality

    // Voice note: Pro check, microphone permission, then the recording sheet.
    @ObservedObject private var pro = ProStore.shared
    @State private var voiceNote: VoiceNoteModel?
    @State private var showProSheet = false
    /// Record was tapped without Pro; the recording sheet opens once Pro arrives.
    @State private var voiceAfterPro = false
    /// Between the tap on Record and the sheet: Pro and permission checks.
    @State private var isOpeningVoice = false

    // "Clean a photo": a screen of its own, unrelated to hiding messages.
    @StateObject private var photoCleanup = PhotoCleanupModel(limits: .app)
    @State private var showPhotoCleanup = false

    struct AttachedFile: Equatable {
        let name: String
        let data: Data
        /// Set for a compressed gallery photo, so it can be recompressed.
        var photo: AttachedPhoto? = nil
        /// Set for a recorded voice note, so it can be heard again.
        var voice: VoiceRecorder.Recording? = nil
    }

    struct AttachedPhoto: Equatable {
        let source: Data
        let settings: PhotoCompressionSettings
        let thumbnail: UIImage?
    }

    // Encryption / compression / size — `encryption` and `compression` are
    // session-only choices; `imageSize` is a persisted user preference.
    @State private var encryption: EncryptionAlgorithm = .aesGCM
    @State private var compression: CompressionAlgorithm = .zlib
    @AppStorage(AppStorageKeys.imageSizePolicy) private var imageSizeRaw: Int = ImageSizePolicy.standard.rawValue
    @State private var password: String = ""
    @State private var isPasswordVisible = false

    // Contacts instead of a password. Only the name and id are kept here; the
    // keys stay in the store, which closes when the app leaves the screen.
    @ObservedObject private var contacts = ContactStore.shared
    @State private var secretMode: SecretMode = .password
    @State private var recipient: Recipient?
    @State private var contactsPurpose: ContactsPurpose?
    /// What to go on with once the contacts sheet has closed.
    @State private var decryptsAfterContacts = false
    /// Whose key opened the message on screen.
    @State private var extractedFrom: LocalizedStringResource?
    /// To notice, on return, a wipe made meanwhile in the share extension.
    @State private var wipeFingerprint: Data?

    private struct Recipient: Equatable {
        let id: UUID
        let name: String
    }

    private enum ContactsPurpose: Identifiable {
        case choose, decrypt
        var id: Self { self }
    }

    @State private var settingsExpanded: Bool = false

    // A typo in a hidden password would make the message unrecoverable, so it's
    // typed twice unless the user could see it or it was generated.
    @State private var showPasswordConfirmation = false
    @State private var repeatedPassword = ""
    @State private var confirmedPassword: String?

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
    /// The share sheet holds the picture just made, not an extracted file.
    @State private var sharesCarrier = false

    /// User preference: skip the "send as a file" reminder before sharing.
    @AppStorage(AppStorageKeys.hideExportWarning) private var hideExportWarning = false

    /// First-launch onboarding flag.
    @AppStorage(AppStorageKeys.hasSeenOnboarding) private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    @State private var tourFrames: [TourTarget: CGRect] = [:]

    // Loader
    @State private var isLoading = false
    @State private var loadingTitle: LocalizedStringResource = L10n.Status.processing

    // Capacity indicator
    @State private var capacityBytes: Int = 0
    @State private var usedBytes: Int = 0
    @State private var usageTask: Task<Void, Never>?

    // Delay after wrong passwords, kept per image across launches.
    @ObservedObject private var decodeBackoff = DecodeBackoffStore.shared

    private var currentImageID: String? {
        probe?.salt?.base64EncodedString()
    }
    private var decodeLockedUntil: Date? {
        decodeBackoff.state.lockedUntil(for: currentImageID)
    }
    private var isDecodeLocked: Bool {
        decodeLockedUntil.map { $0 > Date() } ?? false
    }

    // Secrets are wiped if the app stays in the background this long. A short
    // grace period lets the user switch apps to fetch a password or some text.
    @Environment(\.scenePhase) private var scenePhase
    @State private var backgroundedAt: Date?
    private static let secretsClearDelay: TimeInterval = 60

    @FocusState private var focusedField: FocusField?

    // Rating request: only after a picture has been sent or a message closed,
    // never over an open one.
    @Environment(\.requestReview) private var requestReview
    @State private var carrierWasShared = false

    /// Image on the left, everything else on the right: the opened iPhone Duo,
    /// iPad in landscape.
    @State private var usesTwoColumns = false

    var body: some View {
        ZStack {
            AppBackground()
            windowSizeReader
            content
            tourOverlay
            if scenePhase == .background || scenePhase == .inactive && !isAskingWhoItIs {
                PrivacyCover()
            }
        }
        // The cover above is for the main screen; this one also hides sheets.
        // The purchase panel makes the app inactive with the Pro sheet behind
        // it, and there is nothing to hide there.
        .sheet(item: $contactsPurpose, onDismiss: contactsClosed, content: contactsSheet)
        .privacyCovered(staysVisibleWhenInactive: { ProStore.shared.isBusy || isAskingWhoItIs })
        .onChangeCompat(of: scenePhase) { phase in handleScenePhase(phase) }
        .onAppear {
            decodeBackoff.state.forgetExpired()
            if scenePhase == .active { contacts.prepare() }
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

    private var imageSizeBinding: Binding<ImageSizePolicy> {
        Binding(
            get: { ImageSizePolicy(rawValue: imageSizeRaw) ?? .standard },
            set: { imageSizeRaw = $0.rawValue }
        )
    }

    /// Measures the window without the keyboard, which would otherwise make a
    /// portrait iPad look wide.
    private var windowSizeReader: some View {
        Color.clear
            .ignoresSafeArea(.keyboard)
            .onGeometryChange(for: Bool.self) { DS.Size.fitsTwoColumns($0.size) } action: { usesTwoColumns = $0 }
            .accessibilityHidden(true)
    }

    private var contentMaxWidth: CGFloat {
        (usesTwoColumns ? DS.Size.twoColumnMaxWidth : DS.Size.contentMaxWidth) + 2 * DS.Spacing.screen
    }

    private var content: some View {
        ScrollViewReader { proxy in
            scrollContent(proxy: proxy)
        }
    }

    private func scrollContent(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            // One layout that changes shape, not two branches: folding the phone
            // must not reset a playing voice note or an open photo.
            let columns = usesTwoColumns
                ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.cardGap))
                : AnyLayout(VStackLayout(spacing: DS.Spacing.cardGap))
            columns {
                VStack(spacing: DS.Spacing.cardGap) {
                    VStack(spacing: DS.Spacing.s) {
                        ImagePickerMenu(
                            displayedImage: displayedCarrier,
                            hasHiddenData: probe?.hasHiddenData == true,
                            onPickPhoto: { presentPicker(.photoLibrary) },
                            onTakePhoto: { presentPicker(.camera) },
                            onPickFile:  { presentPicker(.files) }
                        )
                        .tourTarget(.imagePicker)

                        if let probe, probe.hasHiddenData {
                            HiddenDataSummary(probe: probe)
                        }
                    }

                    // Offered up front on the empty screen; once there's a carrier,
                    // it moves out of the way of the message. With two columns
                    // it is never in the way.
                    if displayedCarrier == nil || usesTwoColumns { cleanPhotoCard }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: DS.Spacing.cardGap) {
                    // In decrypt mode (the image already carries hidden data) the
                    // embed-side UI is irrelevant — and showing it suggests
                    // re-encoding would be a routine action when it actually
                    // destroys the existing payload. Hide it.
                    if probe?.hasHiddenData != true {
                        messageCard
                            .tourTarget(.messageField)
                            .id(FocusField.message)
                    }

                    lockAndSettings

                    // Live, persistent lockout countdown.
                    if !usesContact, let until = decodeLockedUntil, until > Date() {
                        LockoutBanner(until: until) {
                            decodeBackoff.state.unlock()
                        }
                    }

                    if let banner = statusBanner {
                        StatusBannerView(banner: banner)
                    }

                    if let decodeHint {
                        hintText(decodeHint)
                    }

                    extractedResultView

                    if encodedImage != nil {
                        hintText(L10n.Export.zipHint)
                        if !isEncodedForContact {
                            InviteButton(title: L10n.Invite.question)
                                .frame(maxWidth: .infinity)
                        }

                        // Checking the image just made is a minor action now.
                        if canDecode {
                            Button(L10n.Action.decrypt) { decryptTapped() }
                                .buttonStyle(TertiaryActionStyle())
                                .disabled(isLoading || decryptDisabled)
                                .frame(maxWidth: .infinity)
                        }
                    }

                    if displayedCarrier != nil && !usesTwoColumns { cleanPhotoCard }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, DS.Spacing.screen)
            .padding(.vertical, DS.Spacing.m)
            .frame(maxWidth: contentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .dsTopBar { header }
        .dsBottomBar {
            if let mode = dockMode {
                HStack(spacing: 0) {
                    // Under the right column, so the image stays clear.
                    if usesTwoColumns {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                    ActionDock(
                        mode: mode,
                        decryptDisabled: decryptDisabled,
                        isLoading: isLoading,
                        onEncode: embedTapped,
                        onDecode: { decryptTapped() },
                        onExport: exportTapped,
                        onShareZip: {
                            focusedField = nil
                            Task { await presentShareSheet(asZip: true) }
                        }
                    )
                    .tourTarget(.actionButtons)
                    // The dock has a screen margin of its own; the columns
                    // are only a card gap apart.
                    .padding(.leading, usesTwoColumns ? DS.Spacing.cardGap / 2 - DS.Spacing.screen : 0)
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: contentMaxWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .onPreferenceChange(TourFramesKey.self) { tourFrames = $0 }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .overlay { LoadingOverlay(isVisible: isLoading, title: loadingTitle) }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoLibraryPicker(isPresented: $showPhotoPicker, onPick: use) { msg in
                statusBanner = .error(text: msg)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(isPresented: $showCamera, onPick: use)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showFiles) {
            FileImagePicker(isPresented: $showFiles, onPick: use) { msg in
                statusBanner = .error(text: msg)
            }
        }
        .sheet(isPresented: $showShareSheet, onDismiss: cleanupTempExport) {
            if let url = exportFileURL {
                ShareSheet(activityItems: [url]) { carrierWasShared = sharesCarrier }
            }
        }
        .sheet(isPresented: $showPhotoAttachmentPicker) {
            PhotoAttachmentPicker(isPresented: $showPhotoAttachmentPicker, onPick: photoPicked) { msg in
                statusBanner = .error(text: msg)
            }
        }
        .sheet(item: $photoCompression) { model in
            PhotoCompressionSheet(
                model: model,
                onCancel: { photoCompression = nil },
                onAttach: { settings, data in attachPhoto(source: model.source, settings: settings, data: data) }
            )
        }
        .sheet(item: $voiceNote, onDismiss: voiceNoteClosed) { model in
            VoiceNoteSheet(
                model: model,
                onCancel: { voiceNote = nil },
                onAttach: attachVoice
            )
        }
        .sheet(isPresented: $showProSheet, onDismiss: proSheetClosed) {
            ProSheet(
                store: pro,
                onClose: {
                    voiceAfterPro = false
                    showProSheet = false
                },
                onUnlocked: { showProSheet = false }
            )
        }
        .sheet(isPresented: $showPhotoCleanup, onDismiss: photoCleanup.reset) {
            PhotoCleanupScreen(model: photoCleanup) { showPhotoCleanup = false }
                .presentationDragIndicator(.visible)
                .dsSheetBackground()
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
        .alert(Text(L10n.Field.repeatPassword), isPresented: $showPasswordConfirmation) {
            SecureField(String(localized: L10n.Field.password), text: $repeatedPassword)
            Button(L10n.Export.cancel, role: .cancel) { repeatedPassword = "" }
            Button(L10n.Export.continue, action: passwordRepeated)
        } message: {
            Text(L10n.Field.repeatPasswordReason)
        }
        .scrollDismissesKeyboard(.interactively)
        .onTapGesture { focusedField = nil }
        // Other apps invoke Veilix through the system share sheet ("Open in
        // Veilix") — iOS delivers the picked image file URL here.
        .onOpenURL { url in handleIncomingURL(url) }
        .onChangeCompat(of: selectedImage) { newImage in
            handleNewImage(newImage)
            capacityBytes = capacity(for: newImage)
        }
        .onChangeCompat(of: message)      { _ in recomputeUsedBytes() }
        .onChangeCompat(of: attachedFile) { _ in recomputeUsedBytes() }
        .onChangeCompat(of: compression)  { _ in recomputeUsedBytes() }
        .onChangeCompat(of: encryption)   { _ in recomputeUsedBytes() }
        .onChangeCompat(of: imageSizeRaw) { _ in
            capacityBytes = capacity(for: selectedImage)
        }
        // Keyboard avoidance: scroll the focused field into view (centered)
        // when the keyboard appears.
        .onChangeCompat(of: focusedField) { new in
            guard let new else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                proxy.scrollTo(new, anchor: .center)
            }
        }
    }

    // MARK: - Composable views

    private var header: some View {
        Text(verbatim: "Veilix")
            .font(DS.Typography.screenTitle)
            .foregroundStyle(DS.Palette.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .accessibilityAddTraits(.isHeader)
    }

    private var displayedCarrier: UIImage? { encodedImage ?? selectedImage }

    private var lockAndSettings: some View {
        VStack(spacing: DS.Spacing.cardGap) {
            if requiresPassword {
                secretCard
                    .id(FocusField.password)
            }

            SettingsCard(
                encryption: $encryption,
                compression: $compression,
                imageSize: imageSizeBinding,
                isExpanded: $settingsExpanded
            )
        }
        .tourTarget(.settingsCard)
    }

    private func contactsSheet(for purpose: ContactsPurpose) -> some View {
        ContactsScreen(
            store: contacts,
            onChoose: { contact in
                recipient = Recipient(id: contact.id, name: contact.name)
                contactsPurpose = nil
            },
            onOpened: { erased in
                if erased { wipeOpenSecrets() }
                if purpose == .decrypt {
                    decryptsAfterContacts = true
                    contactsPurpose = nil
                }
            },
            onClose: { contactsPurpose = nil }
        )
        .presentationDragIndicator(.visible)
        .dsSheetBackground()
    }

    @ViewBuilder
    private var secretCard: some View {
        // When the probe says the image already needs a password, we're in
        // decrypt mode: the strength of someone else's password is meaningless
        // to the typist, and there's no new one to generate.
        let isChoosing = probe?.requiresPassword != true
        if knowsOnlyPasswords {
            PasswordCard(
                password: $password,
                isVisible: $isPasswordVisible,
                focus: $focusedField,
                isChoosingPassword: isChoosing,
                onGenerate: generatePassword
            )
        } else {
            SecretCard(
                mode: $secretMode,
                contactName: recipient?.name,
                onChooseContact: isChoosing ? { chooseContact() } : nil,
                password: $password,
                isPasswordVisible: $isPasswordVisible,
                focus: $focusedField,
                isChoosingPassword: isChoosing,
                onGenerate: generatePassword
            )
        }
    }

    private func chooseContact() {
        focusedField = nil
        contactsPurpose = .choose
    }

    /// Face ID makes the app inactive. Covering the main screen for that would
    /// only flicker; the contacts screens are covered regardless.
    private var isAskingWhoItIs: Bool {
        contacts.isAuthenticating && contactsPurpose == nil
    }

    private var cleanPhotoCard: some View {
        CleanPhotoCard {
            focusedField = nil
            showPhotoCleanup = true
        }
    }

    private func hintText(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(DS.Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.xs)
    }

    private var messageCard: some View {
        MessageCard(
            showsChips: attachedFile == nil,
            onAttachFile: {
                focusedField = nil
                showAttachmentImporter = true
            },
            onAttachPhoto: {
                focusedField = nil
                showPhotoAttachmentPicker = true
            },
            onRecordVoice: recordVoiceTapped
        ) {
            attachmentSection
        } footer: {
            if capacityBytes > 0 {
                CapacityIndicator(
                    usedBytes: usedBytes,
                    capacityBytes: capacityBytes,
                    approxCharsRemaining: approxCharsRemaining,
                    warnsAboutDetectability: encryption.requiresPassword
                )
            }
        }
    }

    @ViewBuilder
    private var attachmentSection: some View {
        if let file = attachedFile, let voice = file.voice {
            AttachmentRow(
                name: file.name,
                size: file.data.count,
                duration: voice.duration,
                systemImage: Icons.voiceNote,
                tapHint: L10n.Voice.editHint,
                onTap: { openVoiceNote(existing: voice) },
                onRemove: { attachedFile = nil }
            )
        } else if let file = attachedFile {
            AttachmentRow(
                name: file.name,
                size: file.data.count,
                thumbnail: file.photo?.thumbnail,
                onTap: file.photo.map { photo in { editAttachedPhoto(photo) } },
                onRemove: { attachedFile = nil }
            )
        } else {
            MessageField(message: $message, focus: $focusedField)
        }
    }

    @ViewBuilder
    private var extractedResultView: some View {
        if extractedPayload != nil, let extractedFrom {
            Label { Text(extractedFrom) } icon: { Image(systemName: Icons.contact) }
                .font(DS.Typography.cardTitle)
                .foregroundStyle(DS.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        switch extractedPayload {
        case .text(let s)?:
            ExtractedSection(text: s) { closeExtracted() }
        case .file(let name, let data)?:
            ExtractedFileSection(
                name: name,
                data: data,
                previewMaxEdge: ImagePreviewDecoder.appMaxEdge,
                onSave:  { Task { await saveExtractedFile(name: name, data: data) } },
                onClear: { closeExtracted() }
            )
        case nil:
            EmptyView()
        }
    }

    /// An image with no readable marker, while the user isn't composing anything
    /// of their own. Decode-side guidance would only compete with embedding then.
    private var isIdleOnUnmarkedImage: Bool {
        probe?.hasHiddenData == false
            && message.isEmpty
            && attachedFile == nil
            && extractedPayload == nil
    }

    /// A password-protected image gives no sign of what it holds, so any image
    /// in a format that could carry data might be one.
    private var mayHoldProtectedData: Bool {
        isIdleOnUnmarkedImage
            && encryption.requiresPassword
            && selectedImageFormat.canCarryData
    }

    private var decodeHint: LocalizedStringResource? {
        guard isIdleOnUnmarkedImage else { return nil }
        // It tells to type a password; for contacts the card has its own hint.
        if mayHoldProtectedData { return usesContact ? nil : L10n.Status.stealthHint }
        return selectedImageFormat.lossyName.map(L10n.Status.cannotCarryData)
    }

    private var requiresPassword: Bool {
        encryption.requiresPassword || probe?.requiresPassword == true
    }

    /// Images of the older formats, with a marker inside.
    private var knowsOnlyPasswords: Bool { probe?.hasMarker == true }

    private var usesContact: Bool {
        secretMode == .contact && requiresPassword && !knowsOnlyPasswords
    }

    private var canDecode: Bool {
        probe?.hasHiddenData == true || mayHoldProtectedData
    }

    private var decryptDisabled: Bool {
        !usesContact && (decodeNeedsPassword && password.isEmpty || isDecodeLocked)
    }

    /// What the bottom dock offers now; nil hides it.
    private var dockMode: ActionDock.Mode? {
        if encodedImage != nil { return .export }
        guard canEncode || canDecode else { return nil }
        return .compose(
            embedLabel: attachedFile != nil ? L10n.Action.embedFile : L10n.Action.embedText,
            canEncode: canEncode,
            canDecode: canDecode,
            hiddenDataKnown: probe?.hasHiddenData == true
        )
    }

    private var decodeNeedsPassword: Bool {
        probe?.hasHiddenData != true || probe?.requiresPassword == true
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

    private nonisolated static func capacity(for image: UIImage?, maxEdge: Int?) -> Int {
        guard let cg = image?.cgImage else { return 0 }
        let longEdge = max(cg.width, cg.height)
        let scale: Double
        if let maxEdge, longEdge > maxEdge {
            scale = Double(maxEdge) / Double(longEdge)
        } else {
            scale = 1.0
        }
        let w = Int((Double(cg.width)  * scale).rounded(.down))
        let h = Int((Double(cg.height) * scale).rounded(.down))
        let rgbBits = w * h * 3
        let bodyBits = max(0, rgbBits - PayloadHeader.bitSize) * 9 / 10
        return bodyBits / 8
    }

    private func capacity(for image: UIImage?) -> Int {
        let policy = ImageSizePolicy(rawValue: imageSizeRaw) ?? .standard
        return Self.capacity(for: image, maxEdge: policy.maxEdge)
    }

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
    /// file URL so AirDrop/Files/Mail preserve the bytes exactly. A loader is
    /// shown because pngData() on a 2048-edge image is ~50–100 ms. Messengers
    /// recompress images, so for them the PNG goes inside a ZIP.
    private func presentShareSheet(asZip: Bool = false) async {
        guard let image = encodedImage else { return }

        loadingTitle = L10n.Action.preparingExport
        isLoading = true
        defer { isLoading = false }

        let url: URL? = await Task.detached(priority: .userInitiated) { () -> URL? in
            guard let png = image.pngData() else { return nil }
            let pngName = TempExportStore.neutralFileName(extension: "png")
            guard asZip else {
                return try? TempExportStore.write(png, fileName: pngName)
            }
            guard let zip = ZipArchive.makeStored(fileName: pngName, contents: png) else {
                return nil
            }
            return try? TempExportStore.write(
                zip,
                fileName: TempExportStore.neutralFileName(extension: "zip")
            )
        }.value

        guard let url else {
            statusBanner = .error(L10n.Error.pngExportFailed)
            return
        }
        exportFileURL = url
        sharesCarrier = true
        wipeFingerprint = contacts.duress.fingerprint
        showShareSheet = true
    }

    private func cleanupTempExport() {
        // The share sheet of this very app offers the extension too.
        clearIfErasedElsewhere()
        if carrierWasShared {
            carrierWasShared = false
            ReviewRequest().recordSuccess()
            askForReviewIfDue()
        }
        guard let url = exportFileURL else { return }
        TempExportStore.remove(url)
        exportFileURL = nil
    }

    private func closeExtracted() {
        extractedPayload = nil
        askForReviewIfDue()
    }

    private func askForReviewIfDue() {
        guard ReviewRequest().takeIfDue() else { return }
        Task {
            // Let the sheet or the card go away first.
            try? await Task.sleep(nanoseconds: 700_000_000)
            requestReview()
        }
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

            let picked = (try? Data(contentsOf: url)).flatMap(PickedImage.init(data:))

            await MainActor.run {
                isLoading = false
                if let picked {
                    use(picked)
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

    private func photoPicked(_ source: Data) {
        presentPhotoCompression(
            source: source,
            settings: PhotoCompressionSettings(storedEdge: photoMaxEdge, storedQuality: photoQuality)
        )
    }

    private func editAttachedPhoto(_ photo: AttachedPhoto) {
        focusedField = nil
        presentPhotoCompression(source: photo.source, settings: photo.settings)
    }

    private func presentPhotoCompression(source: Data, settings: PhotoCompressionSettings) {
        photoCompression = PhotoCompressionModel(
            source: source,
            settings: settings,
            capacityBytes: capacityBytes,
            requiresPassword: encryption.requiresPassword
        )
    }

    private func attachPhoto(source: Data, settings: PhotoCompressionSettings, data: Data) {
        photoCompression = nil
        photoMaxEdge = settings.maxEdge
        photoQuality = settings.quality
        let thumbnail = ImagePreviewDecoder.thumbnail(of: data, maxEdge: 160).map(UIImage.init(cgImage:))
        attachedFile = AttachedFile(
            name: PhotoAttachmentCompressor.fileName,
            data: data,
            photo: AttachedPhoto(source: source, settings: settings, thumbnail: thumbnail)
        )
        // Same as attaching a file: the photo replaces any typed text.
        message = ""
        statusBanner = nil
        // JPEG is already compressed; another pass only costs time.
        compression = .none
    }

    // MARK: - Voice note

    private func recordVoiceTapped() {
        focusedField = nil
        // The checks below can wait on the App Store; a second tap meanwhile
        // must not start a second recording sheet.
        guard !isOpeningVoice, voiceNote == nil else { return }
        isOpeningVoice = true
        Task {
            defer { isOpeningVoice = false }
            if !pro.isUnlocked {
                loadingTitle = L10n.Status.processing
                isLoading = true
            }
            let allowed = await pro.ensureAccess()
            isLoading = false
            guard allowed else {
                voiceAfterPro = true
                showProSheet = true
                return
            }
            await openVoiceRecorder()
        }
    }

    private func proSheetClosed() {
        guard voiceAfterPro else { return }
        voiceAfterPro = false
        if pro.isUnlocked {
            Task { await openVoiceRecorder() }
        }
    }

    private func openVoiceRecorder() async {
        switch VoiceRecorder.permission {
        case .granted:
            break
        case .denied:
            statusBanner = .error(L10n.Voice.microphoneDenied)
            return
        case .undetermined:
            guard await VoiceRecorder.requestPermission() else {
                statusBanner = .error(L10n.Voice.microphoneDenied)
                return
            }
        }
        openVoiceNote(existing: nil)
    }

    private func openVoiceNote(existing: VoiceRecorder.Recording?) {
        focusedField = nil
        guard voiceNote == nil else { return }
        voiceNote = VoiceNoteModel(
            capacityBytes: capacityBytes,
            requiresPassword: encryption.requiresPassword,
            existing: existing
        )
    }

    private func voiceNoteClosed() {
        voiceNote?.cancel()
        voiceNote = nil
    }

    private func attachVoice(_ recording: VoiceRecorder.Recording) {
        voiceNote?.cancel()
        voiceNote = nil
        attachedFile = AttachedFile(
            name: VoiceNoteBudget.fileName,
            data: recording.data,
            voice: recording
        )
        // Same as attaching a file: the note replaces any typed text.
        message = ""
        statusBanner = nil
        // AAC is already compressed; another pass only costs time.
        compression = .none
    }

    /// Writes the decoded file to a temp URL using its original name and
    /// surfaces the share sheet so the user can "Save to Files" or share
    /// elsewhere. Reuses the same plumbing as PNG export.
    private func saveExtractedFile(name: String, data: Data) async {
        loadingTitle = L10n.Action.preparingExport
        isLoading = true
        defer { isLoading = false }

        do {
            exportFileURL = try TempExportStore.write(
                data,
                fileName: PayloadEnvelope.sanitizedFileName(name)
            )
            sharesCarrier = false
            wipeFingerprint = wipeFingerprint ?? contacts.duress.fingerprint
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

    private func generatePassword() {
        let generated = PasswordGenerator.generate()
        password = generated
        confirmedPassword = generated
        // Shown so it can be read and copied, because nobody else knows it yet.
        isPasswordVisible = true
        statusBanner = .info(L10n.Status.savePassword)
    }

    private func embedTapped() {
        focusedField = nil
        if usesContact {
            Task { await encodeForContact() }
            return
        }
        let needsConfirmation = encryption.requiresPassword
            && !password.isEmpty
            && !isPasswordVisible
            && password != confirmedPassword
        if needsConfirmation {
            repeatedPassword = ""
            showPasswordConfirmation = true
        } else {
            Task { await encodeMessage() }
        }
    }

    private func encodeForContact() async {
        guard let recipient else {
            statusBanner = .error(L10n.Contacts.contactRequired)
            return
        }
        // Closed again if the app has been away since the contact was chosen.
        await contacts.unlock()
        guard let book = contacts.book else {
            showContactsProblem(for: .choose)
            return
        }
        guard let contact = book.contacts.first(where: { $0.id == recipient.id }) else {
            self.recipient = nil
            statusBanner = .error(L10n.Contacts.contactRequired)
            return
        }
        await encodeMessage(contactKey: contact.send)
    }

    private func showContactsProblem(for purpose: ContactsPurpose) {
        if contacts.phase == .locked {
            statusBanner = .error(L10n.Contacts.contactsLocked)
        } else {
            contactsPurpose = purpose
        }
    }

    private func passwordRepeated() {
        let matches = repeatedPassword == password
        repeatedPassword = ""
        guard matches else {
            statusBanner = .error(L10n.Error.passwordsDontMatch)
            return
        }
        confirmedPassword = password
        Task { await encodeMessage() }
    }

    private func use(_ picked: PickedImage) {
        selectedImageFormat = picked.format
        selectedImage = picked.image
    }

    private func handleNewImage(_ image: UIImage?) {
        // Reset per-image state. The decode back-off is keyed by image, so it
        // needs no reset here and returns if the same image is picked again.
        encodedImage = nil
        extractedPayload = nil
        statusBanner = nil
        probe = nil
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

    private func encodeMessage(contactKey: Data? = nil) async {
        guard let image = selectedImage, let payload = currentPayload else { return }
        focusedField = nil
        statusBanner = nil

        let policy = ImageSizePolicy(rawValue: imageSizeRaw) ?? .standard
        let options = StegoOptions(
            encryption: encryption,
            compression: compression,
            password: contactKey == nil ? password : "",
            maxImageEdge: policy.maxEdge,
            contactKey: contactKey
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
            isEncodedForContact = contactKey != nil
            message = ""
            attachedFile = nil
            statusBanner = .success(L10n.Status.doneEmbedded)
            // A protected image can't be recognized by reading it, but here we
            // know what was just embedded.
            var embedded = await SteganographyService.probe(result)
            embedded.hasHiddenData = true
            embedded.encryption = encryption
            embedded.compression = compression
            probe = embedded
            settingsExpanded = false
        } catch let error as StegoError {
            statusBanner = .error(text: error.localizedDescription)
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    // MARK: - App lifecycle

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .background:
            if backgroundedAt == nil { backgroundedAt = Date() }
            // Nothing is recorded off screen; what was said so far is kept.
            voiceNote?.stop()
            contacts.lock()
            wipeFingerprint = wipeFingerprint ?? contacts.duress.fingerprint
        case .active:
            contacts.prepare()
            clearIfErasedElsewhere()
            if let backgroundedAt,
               Date().timeIntervalSince(backgroundedAt) >= Self.secretsClearDelay {
                clearSecrets()
            }
            backgroundedAt = nil
        default:
            break
        }
    }

    /// A wipe in the share extension has to reach what is open here.
    private func clearIfErasedElsewhere() {
        defer { wipeFingerprint = nil }
        guard let before = wipeFingerprint, let now = contacts.duress.fingerprint, now != before else { return }
        contacts.lock()
        clearSecrets()
        SensitivePasteboard.clear()
        TempExportStore.removeAll()
    }

    private func clearSecrets() {
        recipient = nil
        let hadSecrets = !password.isEmpty || !message.isEmpty
            || attachedFile != nil || extractedPayload != nil || voiceNote != nil
        guard hadSecrets else { return }
        password = ""
        confirmedPassword = nil
        repeatedPassword = ""
        isPasswordVisible = false
        message = ""
        attachedFile = nil
        photoCompression = nil
        voiceNote?.cancel()
        voiceNote = nil
        extractedPayload = nil
        statusBanner = .info(L10n.Status.secretsCleared)
    }

    /// After the wipe password. The typed password stays in its field, as after
    /// any wrong one.
    private func wipeOpenSecrets() {
        confirmedPassword = nil
        repeatedPassword = ""
        message = ""
        attachedFile = nil
        photoCompression = nil
        voiceNote?.cancel()
        voiceNote = nil
        extractedPayload = nil
        recipient = nil
    }

    // MARK: - Decode + backoff

    private func decryptTapped() {
        focusedField = nil
        if usesContact {
            Task { await decodeFromContact() }
            return
        }
        // Live LockoutBanner already shows the countdown when locked, and the
        // Decrypt button is disabled too — so a tap here usually means user
        // managed to fire just at the boundary. Bail silently.
        if isDecodeLocked { return }
        Task { await decodeMessage() }
    }

    private func contactsClosed() {
        // The contact may have been renamed or deleted there.
        if let recipient, let book = contacts.book {
            self.recipient = book.contacts.first { $0.id == recipient.id }
                .map { Recipient(id: $0.id, name: $0.name) }
        }
        guard decryptsAfterContacts else { return }
        decryptsAfterContacts = false
        Task { await decodeFromContact() }
    }

    /// Wrong contacts are nobody's guess at a password, so nothing is counted
    /// or remembered about the image.
    private func decodeFromContact() async {
        guard let image = encodedImage ?? selectedImage else { return }
        statusBanner = nil
        extractedPayload = nil
        await contacts.unlock()
        guard let book = contacts.book else {
            showContactsProblem(for: .decrypt)
            return
        }

        loadingTitle = L10n.Status.extractingData
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await SteganographyService.decode(from: image, contacts: book.contacts)
            show(result.decoded, from: result.isOwn
                ? L10n.Contacts.contactSentTo(result.contact.name)
                : L10n.Contacts.contactFrom(result.contact.name))
        } catch StegoError.wrongPasswordOrCorrupted {
            statusBanner = .error(L10n.Contacts.contactNoneMatched)
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }

    private func show(_ decoded: SteganographyService.Decoded, from sender: LocalizedStringResource?) {
        extractedPayload = decoded.payload
        extractedFrom = sender
        ReviewRequest().recordSuccess()
        // A protected image is recognized only now: switch to reading it, as
        // for an image whose marker was found on opening.
        guard probe?.hasHiddenData != true else { return }
        var opened = probe ?? SteganographyService.ProbeResult(hasHiddenData: true)
        opened.hasHiddenData = true
        opened.encryption = decoded.encryption
        opened.compression = decoded.compression
        probe = opened
    }

    private func decodeMessage() async {
        guard let image = encodedImage ?? selectedImage else { return }
        statusBanner = nil
        extractedPayload = nil

        loadingTitle = L10n.Status.extractingData
        isLoading = true
        defer { isLoading = false }

        // Checked first, and the image is then read as usual either way: the
        // answer and the time it takes have to be the same.
        let erased = password.isEmpty ? false : await contacts.eraseIfWipePassword(password)
        if erased { wipeOpenSecrets() }

        do {
            let decoded = try await SteganographyService.decodeDetailed(from: image, password: password)
            if erased, decoded.encryption.requiresPassword { throw StegoError.wrongPasswordOrCorrupted }
            decodeBackoff.state = DecodeBackoff()
            show(decoded, from: nil)
        } catch StegoError.noHiddenData {
            statusBanner = .info(L10n.Error.noHiddenData)
        } catch StegoError.wrongPasswordOrCorrupted {
            decodeBackoff.state.recordFailure(imageID: currentImageID ?? "")
            statusBanner = .error(
                probe?.hasHiddenData == true ? L10n.Error.wrongPassword : L10n.Error.wrongPasswordOrNoData
            )
        } catch let error as StegoError {
            statusBanner = .error(text: error.localizedDescription)
        } catch {
            statusBanner = .error(text: error.localizedDescription)
        }
    }
}

#Preview {
    MainView()
}
