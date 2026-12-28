//
//  PhotoCleanupFiles.swift
//  Veilix
//
//  Files behind the "Clean a photo" screen: bringing photos in from a picker or
//  the share sheet, and saving clean copies to Photos. Working copies live in
//  `TempExportStore` and go away when the screen closes.
//

import Photos
import UIKit
import UniformTypeIdentifiers

nonisolated enum PhotoCleanupFiles {
    enum SaveFailure: Error {
        case notAllowed
        case failed
    }

    // MARK: - Bringing photos in

    /// Copies the photo a provider offers. The file is used when there is one,
    /// because only its bytes show what the photo really carries.
    static func importPhoto(from provider: NSItemProvider) async -> URL? {
        for type in imageTypes(offered: provider.registeredTypeIdentifiers) {
            if let url = await fileCopy(from: provider, type: type) { return url }
        }
        // Some apps hand over a decoded picture and no file at all.
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { image, _ in
                let data = (image as? UIImage)?.pngData()
                continuation.resume(returning: data.flatMap { try? TempExportStore.write($0, fileName: sourceName) })
            }
        }
    }

    /// The types to ask a provider for, best first. The share sheet of Photos
    /// lists a JPEG it would re-encode on the spot ahead of the original HEIC,
    /// so the HEIC goes first here: it can be cleaned without quality loss.
    static func imageTypes(offered: [String]) -> [String] {
        let images = offered.filter { UTType($0)?.conforms(to: .image) == true }
        let originals = images.filter { UTType($0).map { $0.conforms(to: .heic) || $0.conforms(to: .heif) } == true }
        return originals + images.filter { !originals.contains($0) }
    }

    private static func fileCopy(from provider: NSItemProvider, type: String) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                // The file is gone once this closure returns.
                continuation.resume(returning: url.flatMap(copy))
            }
        }
    }

    /// Copies a file chosen in Files.
    static func importPhoto(from url: URL) -> URL? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return copy(url)
    }

    private static let sourceName = "source"

    private static func copy(_ url: URL) -> URL? {
        try? TempExportStore.copy(url, fileName: sourceName)
    }

    // MARK: - Saving to Photos

    /// Adds the files as new photos. Asks only for permission to add, so the
    /// library itself stays closed to the app.
    static func saveToPhotos(_ urls: [URL]) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveFailure.notAllowed }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for url in urls {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
            }
        } catch {
            throw SaveFailure.failed
        }
    }
}
