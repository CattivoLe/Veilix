//
//  ShareDecryptModel.swift
//  VeilixShare
//

import Combine
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

final class ShareDecryptModel: ObservableObject {
    enum Phase {
        case loading
        case failed(LocalizedStringResource)
        case ready(PickedImage, SteganographyService.ProbeResult)
        /// A large photo in a lossy format, by name. There can't be a message
        /// in it, so it is never decoded in full.
        case lossy(preview: UIImage?, format: String)
    }

    nonisolated static let acceptedTypes: [UTType] = [.image, .zip]

    /// Extensions get far less memory than apps. An RGBA buffer for this many
    /// pixels is about 50 MB, and decoding briefly holds two of them. It covers
    /// everything up to the app's Large (4096) export size.
    private nonisolated static let pixelLimit = 13_000_000
    /// A PNG of `pixelLimit` pixels with incompressible data is about this big.
    private nonisolated static let fileSizeLimit = 60 * 1024 * 1024

    /// Same grace period as the app: long enough to fetch a password elsewhere.
    private static let secretsClearDelay: TimeInterval = 60

    @Published private(set) var phase: Phase = .loading
    @Published var password = ""
    @Published var secretMode: SecretMode = .password
    /// Whose key opened the message on screen.
    @Published private(set) var payloadFrom: LocalizedStringResource?
    @Published var payload: Payload?
    @Published var banner: StatusBanner?
    @Published private(set) var isWorking = false
    @Published private(set) var isHostActive = true
    @Published var exportURL: ExportedFile?

    let contacts = ContactStore()

    private var backgroundedAt: Date?
    /// Kept apart from `exportURL`: SwiftUI clears that binding before any of
    /// the closing callbacks run, and the decrypted file must still be deleted.
    private var fileToRemove: URL?

    struct ExportedFile: Identifiable {
        let url: URL
        var id: URL { url }
    }

    // MARK: - Loading

    private enum Loaded: @unchecked Sendable {
        case image(PickedImage)
        case lossy(preview: UIImage?, format: String)
        case tooLarge
        case failed
    }

    func load(from provider: NSItemProvider?) {
        guard
            let provider,
            let type = Self.acceptedTypes.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) })
        else {
            phase = .failed(L10n.Error.imageDecodeFailed)
            return
        }
        provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { @Sendable [weak self] item, _ in
            let loaded = Self.read(item)
            Task { @MainActor in
                await self?.finishLoading(loaded)
            }
        }
    }

    private func finishLoading(_ loaded: Loaded) async {
        switch loaded {
        case .image(let picked):
            let probe = await SteganographyService.probe(picked.image)
            phase = .ready(picked, probe)
        case .lossy(let preview, let format):
            phase = .lossy(preview: preview, format: format)
        case .tooLarge:
            phase = .failed(L10n.Share.tooLarge)
        case .failed:
            phase = .failed(L10n.Error.imageDecodeFailed)
        }
    }

    /// Hosts hand over a file URL, raw data or an image object, depending on
    /// the app. The size check comes first so a huge image is never decoded.
    private nonisolated static func read(_ item: NSSecureCoding?) -> Loaded {
        var data = item as? Data
        if let url = item as? URL {
            // Any ZIP can be sent here, and reading it would use up the memory
            // limit before there's a chance to look at what's inside.
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size <= fileSizeLimit else {
                let start = try? FileHandle(forReadingFrom: url).read(upToCount: 16)
                return oversized(CGImageSourceCreateWithURL(url as CFURL, nil), start: start ?? Data())
            }
            data = try? Data(contentsOf: url)
        }
        if let data {
            guard let imageData = PickedImage.imageData(from: data) else { return .failed }
            if let pixels = PickedImage.pixelCount(of: imageData), pixels > pixelLimit {
                return oversized(CGImageSourceCreateWithData(imageData as CFData, nil), start: imageData)
            }
            return PickedImage(data: imageData).map(Loaded.image) ?? .failed
        }
        if let image = item as? UIImage {
            let pixels = image.size.width * image.scale * image.size.height * image.scale
            return Int(pixels) > pixelLimit
                ? .tooLarge
                : .image(PickedImage(image: image, format: .unknown))
        }
        return .failed
    }

    /// Only an image that could hold a message is worth sending to the app.
    private nonisolated static func oversized(_ source: CGImageSource?, start: Data) -> Loaded {
        let format = ImageSourceFormat(sniffing: start)
        guard !format.canCarryData, let name = format.lossyName else { return .tooLarge }
        let preview = source.flatMap {
            ImagePreviewDecoder.lightThumbnail(of: $0, format: format, maxEdge: ImagePreviewDecoder.extensionMaxEdge)
        }
        return .lossy(preview: preview.map { UIImage(cgImage: $0) }, format: name)
    }

    // MARK: - Decrypting

    /// With contacts, a closed list comes back as `.needsPassword`, and the
    /// view then asks for it and calls this again.
    func decryptFromContact() async {
        guard case .ready(let picked, _) = phase else { return }
        banner = nil
        payload = nil
        await contacts.unlock()
        switch contacts.phase {
        case .needsPassword:
            return
        case .locked:
            banner = .error(L10n.Contacts.contactsLocked)
            return
        case .unavailable:
            banner = .error(L10n.Contacts.contactsNeedLock)
            return
        case .newerVersion:
            banner = .error(L10n.Contacts.contactsNewer)
            return
        case .open(let book):
            isWorking = true
            defer { isWorking = false }
            do {
                let result = try await SteganographyService.decode(from: picked.image, contacts: book.contacts)
                payload = result.decoded.payload
                payloadFrom = result.isOwn
                    ? L10n.Contacts.contactSentTo(result.contact.name)
                    : L10n.Contacts.contactFrom(result.contact.name)
            } catch StegoError.wrongPasswordOrCorrupted {
                banner = .error(L10n.Contacts.contactNoneMatched)
            } catch {
                banner = .error(text: error.localizedDescription)
            }
        }
    }

    func decrypt() async {
        guard case .ready(let picked, let probe) = phase else { return }
        banner = nil
        payload = nil
        payloadFrom = nil
        isWorking = true
        defer { isWorking = false }

        // Checked first, and the image is then read as usual either way: the
        // answer and the time it takes have to be the same.
        let erased = password.isEmpty ? false : await contacts.eraseIfWipePassword(password)

        do {
            let decoded = try await SteganographyService.decodeDetailed(from: picked.image, password: password)
            if erased, decoded.encryption.requiresPassword { throw StegoError.wrongPasswordOrCorrupted }
            payload = decoded.payload
        } catch StegoError.noHiddenData {
            banner = .info(L10n.Error.noHiddenData)
        } catch StegoError.wrongPasswordOrCorrupted {
            banner = .error(
                probe.hasHiddenData ? L10n.Error.wrongPassword : L10n.Error.wrongPasswordOrNoData
            )
        } catch {
            banner = .error(text: error.localizedDescription)
        }
    }

    func prepareExport(name: String, data: Data) {
        do {
            let url = try TempExportStore.write(
                data,
                fileName: PayloadEnvelope.sanitizedFileName(name)
            )
            fileToRemove = url
            exportURL = ExportedFile(url: url)
        } catch {
            banner = .error(text: error.localizedDescription)
        }
    }

    /// Called both when the save screen reports back and when its sheet closes.
    func finishExport() {
        if let fileToRemove { TempExportStore.remove(fileToRemove) }
        fileToRemove = nil
    }

    // MARK: - Host app lifecycle

    func hostWillResignActive() {
        // Face ID belongs to what is on screen.
        guard !contacts.isAuthenticating else { return }
        isHostActive = false
    }

    func hostDidEnterBackground() {
        isHostActive = false
        contacts.lock()
        if backgroundedAt == nil { backgroundedAt = Date() }
    }

    func hostDidBecomeActive() {
        isHostActive = true
        if let backgroundedAt,
           Date().timeIntervalSince(backgroundedAt) >= Self.secretsClearDelay,
           !password.isEmpty || payload != nil {
            password = ""
            payload = nil
            banner = .info(L10n.Status.secretsCleared)
        }
        backgroundedAt = nil
    }
}
