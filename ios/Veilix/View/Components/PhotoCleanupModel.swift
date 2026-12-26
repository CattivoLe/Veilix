//
//  PhotoCleanupModel.swift
//  Veilix
//
//  State of the "Clean a photo" screen: photos come in, what they carry is
//  shown, and clean copies are made one at a time. Used by the app and by the
//  "Clean Photo" action, which differ in how much memory they may use.
//

import Combine
import SwiftUI

@MainActor
final class PhotoCleanupModel: ObservableObject {
    enum Phase: Equatable {
        /// Nothing chosen yet.
        case empty
        case loading
        case review
        case cleaning
        case done
    }

    struct Limits: Sendable {
        let pixels: Int
        let fileSize: Int

        nonisolated static let app = Limits(
            pixels: PhotoCleaner.appPixelLimit, fileSize: PhotoCleaner.appFileLimit
        )
        nonisolated static let appExtension = Limits(
            pixels: PhotoCleaner.extensionPixelLimit, fileSize: PhotoCleaner.extensionFileLimit
        )
    }

    struct Photo: Identifiable {
        let id = UUID()
        /// Working copy of the source; nil when it couldn't be read.
        var source: URL?
        var thumbnail: UIImage?
        var findings = PhotoFindings()
        var failure: PhotoCleaner.Failure?
        var clean: CleanCopy?
    }

    struct CleanCopy: Sendable {
        let url: URL
        let isReencoded: Bool
        let lostHDR: Bool
    }

    /// More would be slow to look through on one screen.
    nonisolated static let maxPhotos = 50

    @Published private(set) var phase: Phase = .empty
    @Published private(set) var photos: [Photo] = []
    @Published private(set) var isSaving = false
    @Published var banner: StatusBanner?

    private let limits: Limits
    private var task: Task<Void, Never>?

    init(limits: Limits) {
        self.limits = limits
    }

    /// Photos that could be read, and so can be cleaned.
    var readable: [Photo] { photos.filter { $0.failure == nil } }
    var cleanURLs: [URL] { photos.compactMap { $0.clean?.url } }
    var failures: [PhotoCleaner.Failure] { photos.compactMap(\.failure) }

    // MARK: - Choosing

    func load(_ providers: [NSItemProvider]) {
        load(providers) { await PhotoCleanupFiles.importPhoto(from: $0) }
    }

    func load(_ urls: [URL]) {
        load(urls) { url in
            await Task.detached { PhotoCleanupFiles.importPhoto(from: url) }.value
        }
    }

    private func load<Source>(_ sources: [Source], using importPhoto: @escaping (Source) async -> URL?) {
        guard !sources.isEmpty else { return }
        reset()
        phase = .loading
        let limits = limits
        let sources = sources.prefix(Self.maxPhotos)
        // One photo fills the card, several are shown as small tiles.
        let edge = sources.count == 1 ? 1024 : 300

        task = Task { [weak self] in
            for source in sources {
                let url = await importPhoto(source)
                let photo = await Task.detached(priority: .userInitiated) {
                    Self.inspect(url, limits: limits, thumbnailEdge: edge)
                }.value
                guard let self, !Task.isCancelled else {
                    if let url { TempExportStore.remove(url) }
                    return
                }
                self.photos.append(photo)
            }
            self?.phase = .review
        }
    }

    private nonisolated static func inspect(_ url: URL?, limits: Limits, thumbnailEdge: Int) -> Photo {
        var photo = Photo(source: url)
        guard let url, let data = read(url, limit: limits.fileSize) else {
            photo.failure = url == nil ? .unreadable : .tooLarge
            return photo
        }
        autoreleasepool {
            do {
                photo.findings = try PhotoCleaner.inspect(data)
                photo.thumbnail = PhotoCleaner.thumbnail(
                    of: data, maxEdge: thumbnailEdge, pixelLimit: limits.pixels
                ).map(UIImage.init(cgImage:))
            } catch {
                photo.failure = error as? PhotoCleaner.Failure ?? .unreadable
            }
        }
        return photo
    }

    private nonisolated static func read(_ url: URL, limit: Int) -> Data? {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= limit else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    // MARK: - Cleaning

    func clean() {
        guard phase == .review, !readable.isEmpty else { return }
        phase = .cleaning
        banner = nil
        let limits = limits

        task = Task { [weak self] in
            guard let pending = self?.photos else { return }
            var names: Set<String> = []
            for (index, photo) in pending.enumerated() {
                guard photo.failure == nil, let source = photo.source else { continue }
                let usedNames = names
                let outcome = await Task.detached(priority: .userInitiated) {
                    Self.clean(source, limits: limits, avoiding: usedNames)
                }.value
                guard let self, !Task.isCancelled else {
                    if case .success(let copy) = outcome { TempExportStore.remove(copy.url) }
                    return
                }
                switch outcome {
                case .success(let copy):
                    names.insert(copy.url.lastPathComponent)
                    self.photos[index].clean = copy
                case .failure(let failure):
                    self.photos[index].failure = failure
                }
                TempExportStore.remove(source)
                self.photos[index].source = nil
            }
            self?.phase = .done
        }
    }

    private nonisolated static func clean(
        _ source: URL,
        limits: Limits,
        avoiding usedNames: Set<String>
    ) -> Result<CleanCopy, PhotoCleaner.Failure> {
        autoreleasepool {
            guard let data = read(source, limit: limits.fileSize) else { return .failure(.tooLarge) }
            do {
                let result = try PhotoCleaner.clean(data, pixelLimit: limits.pixels)
                var name = TempExportStore.neutralFileName(extension: result.fileExtension)
                while usedNames.contains(name) {
                    name = TempExportStore.neutralFileName(extension: result.fileExtension)
                }
                let url = try TempExportStore.write(result.data, fileName: name)
                return .success(CleanCopy(url: url, isReencoded: result.isReencoded, lostHDR: result.lostHDR))
            } catch {
                return .failure(error as? PhotoCleaner.Failure ?? .notClean)
            }
        }
    }

    // MARK: - Saving

    func saveCopies() {
        guard !isSaving, !cleanURLs.isEmpty else { return }
        isSaving = true
        let urls = cleanURLs
        Task {
            let outcome: StatusBanner
            do {
                try await PhotoCleanupFiles.saveToPhotos(urls)
                outcome = .success(L10n.Clean.saved)
            } catch PhotoCleanupFiles.SaveFailure.notAllowed {
                outcome = .error(L10n.Clean.photosDenied)
            } catch {
                outcome = .error(L10n.Clean.saveFailed)
            }
            isSaving = false
            // The screen may have been closed or moved on to other photos.
            if cleanURLs == urls { banner = outcome }
        }
    }

    // MARK: - Closing

    /// Forgets the photos and deletes every working file.
    func reset() {
        task?.cancel()
        task = nil
        for photo in photos {
            if let source = photo.source { TempExportStore.remove(source) }
            if let clean = photo.clean { TempExportStore.remove(clean.url) }
        }
        photos = []
        banner = nil
        phase = .empty
    }
}
