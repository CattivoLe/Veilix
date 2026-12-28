//
//  PhotoCleaner.swift
//  Veilix
//
//  Makes a copy of a photo without hidden data, for sending. Metadata is cut
//  out of the file without re-encoding wherever the format allows it; other
//  formats are saved anew in high quality. Every result is read back, and only
//  one that proves clean and looks the same (size, orientation, color profile)
//  is handed over.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum PhotoCleaner {
    enum Failure: Error, Equatable {
        case unreadable
        /// Would need decoding, and there isn't enough memory for that here.
        case tooLarge
        /// The result still held metadata or came out different.
        case notClean
    }

    struct Result: Sendable {
        let data: Data
        let fileExtension: String
        /// The picture was compressed again, not just repacked.
        let isReencoded: Bool
        /// The source had an HDR gain map, and it had to go.
        let lostHDR: Bool
    }

    static let reencodingQuality = 0.95

    /// Decoding takes at least 4 bytes per pixel. An extension is stopped at
    /// around 120 MB, an app has much more.
    static let appPixelLimit = 120_000_000
    static let extensionPixelLimit = 13_000_000
    /// The file itself is held in memory twice: as read and as rebuilt.
    static let appFileLimit = 300 * 1024 * 1024
    static let extensionFileLimit = 30 * 1024 * 1024

    static func inspect(_ data: Data) throws -> PhotoFindings {
        let source = try imageSource(data)
        let traits = try Traits(source)
        let stripped = try? MetadataStripper.strip(data, orientation: traits.orientation)
        return PhotoFindings(source: source, hasUnlistedParts: stripped?.removedMoreThanEXIF ?? false)
    }

    static func clean(_ data: Data, pixelLimit: Int = appPixelLimit) throws -> Result {
        let source = try imageSource(data)
        let traits = try Traits(source)
        let hadHDR = hasGainMap(source)

        if let stripped = try? stripKeepingColor(data, traits: traits),
           isClean(stripped.data, matching: traits, pixelLimit: pixelLimit) {
            return result(stripped, isReencoded: false, hadHDR: hadHDR)
        }

        guard traits.width * traits.height <= pixelLimit else { throw Failure.tooLarge }
        let encoded = try reencode(source, traits: traits)
        let encodedTraits = try Traits(imageSource(encoded))
        guard
            let stripped = try? MetadataStripper.strip(encoded, orientation: encodedTraits.orientation),
            isClean(stripped.data, matching: traits, pixelLimit: pixelLimit)
        else {
            throw Failure.notClean
        }
        return result(stripped, isReencoded: true, hadHDR: hadHDR)
    }

    private static func result(_ output: MetadataStripper.Output, isReencoded: Bool, hadHDR: Bool) -> Result {
        let lostHDR = hadHDR && !((try? imageSource(output.data)).map(hasGainMap) ?? false)
        return Result(
            data: output.data,
            fileExtension: output.container.fileExtension,
            isReencoded: isReencoded,
            lostHDR: lostHDR
        )
    }

    // MARK: - Reading back

    /// Two independent checks: rebuilding the file again finds nothing to
    /// remove, and the system's own reader sees no metadata. Then the picture
    /// is compared with the source.
    static func isClean(_ data: Data, matching traits: Traits, pixelLimit: Int) -> Bool {
        guard
            let source = try? imageSource(data),
            let resultTraits = try? Traits(source),
            resultTraits == traits,
            let again = try? MetadataStripper.strip(data, orientation: resultTraits.orientation),
            !again.removedAnything,
            again.data == data,
            PhotoFindings.leftovers(in: source).isEmpty
        else {
            return false
        }
        // A small decode catches a file that has the right header but broken
        // contents. It may expand the whole picture, so not above the limit.
        guard traits.width * traits.height <= pixelLimit else { return true }
        return thumbnail(of: source, maxEdge: 64, allowEmbedded: false) != nil
    }

    /// How the picture is displayed, from the file's header.
    struct Traits: Equatable, Sendable {
        let width: Int
        let height: Int
        let orientation: Int
        let colorSpace: String?
        let colorModel: String?
        let depth: Int?
        let hasAlpha: Bool

        init(_ source: CGImageSource) throws {
            let index = CGImageSourceGetPrimaryImageIndex(source)
            guard
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                let width = properties[kCGImagePropertyPixelWidth] as? Int,
                let height = properties[kCGImagePropertyPixelHeight] as? Int,
                width > 0, height > 0
            else {
                throw Failure.unreadable
            }
            self.width = width
            self.height = height
            orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
            colorModel = properties[kCGImagePropertyColorModel] as? String
            // An untagged picture is shown as sRGB, and so is one whose EXIF
            // says "sRGB". Losing that tag changes nothing.
            colorSpace = properties[kCGImagePropertyProfileName] as? String
                ?? (colorModel == kCGImagePropertyColorModelRGB as String ? "sRGB IEC61966-2.1" : nil)
            depth = properties[kCGImagePropertyDepth] as? Int
            hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
        }
    }
}

// MARK: - Steps

nonisolated private extension PhotoCleaner {
    static func imageSource(_ data: Data) throws -> CGImageSource {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
            CGImageSourceGetCount(source) > 0
        else {
            throw Failure.unreadable
        }
        return source
    }

    static func stripKeepingColor(_ data: Data, traits: Traits) throws -> MetadataStripper.Output {
        let output = try MetadataStripper.strip(data, orientation: traits.orientation)
        guard
            output.container == .jpeg,
            try Traits(imageSource(output.data)).colorSpace != traits.colorSpace,
            // Reading the color space doesn't decode the picture.
            let image = CGImageSourceCreateImageAtIndex(
                try imageSource(data), 0, [kCGImageSourceShouldCache: false] as CFDictionary
            ),
            let profile = image.colorSpace?.copyICCData()
        else {
            return output
        }
        return try MetadataStripper.strip(data, orientation: traits.orientation, profile: profile as Data)
    }

    /// Saves the picture anew: PNG when the source is lossless or transparent,
    /// otherwise HEIC for HEIC and JPEG for the rest (camera RAW included).
    static func reencode(_ source: CGImageSource, traits: Traits) throws -> Data {
        let type = CGImageSourceGetType(source).flatMap { UTType($0 as String) }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard let image = CGImageSourceCreateImageAtIndex(
            source, index, [kCGImageSourceShouldCache: false] as CFDictionary
        ) else {
            throw Failure.unreadable
        }

        let lossless: [UTType] = [.png, .tiff, .bmp, .ico, .icns]
        let candidates: [UTType]
        if traits.hasAlpha || type.map(lossless.contains) == true {
            candidates = [.png]
        } else if type?.conforms(to: .heif) == true || type == .heic {
            candidates = [.heic, .jpeg]
        } else {
            candidates = [.jpeg]
        }
        // One frame can't stand for an animation.
        let isAnimated = [.gif, .png, .webP].contains(type) && CGImageSourceGetCount(source) > 1
        guard !isAnimated else { throw Failure.notClean }
        // Only these two: no properties of the source are copied over.
        let properties = [
            kCGImageDestinationLossyCompressionQuality: reencodingQuality,
            kCGImagePropertyOrientation: traits.orientation,
        ] as [CFString: Any]
        for candidate in candidates {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                output, candidate.identifier as CFString, 1, nil
            ) else {
                continue
            }
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
            if CGImageDestinationFinalize(destination) { return output as Data }
        }
        throw Failure.unreadable
    }

    static func hasGainMap(_ source: CGImageSource) -> Bool {
        PhotoFindings.auxiliaryTypes(in: source).contains { $0.contains("GainMap") }
    }
}

nonisolated extension PhotoCleaner {
    /// `allowEmbedded` takes the small picture stored in the file, if there is
    /// one: much cheaper than decoding a large photo.
    static func thumbnail(of source: CGImageSource, maxEdge: Int, allowEmbedded: Bool) -> CGImage? {
        let always = kCGImageSourceCreateThumbnailFromImageAlways
        let ifAbsent = kCGImageSourceCreateThumbnailFromImageIfAbsent
        let options: [CFString: Any] = [
            allowEmbedded ? ifAbsent : always: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary)
    }

    /// Above `pixelLimit` a stored thumbnail will do, even a small one.
    static func thumbnail(of data: Data, maxEdge: Int, pixelLimit: Int = appPixelLimit) -> CGImage? {
        guard let source = try? imageSource(data), let traits = try? Traits(source) else { return nil }
        return thumbnail(of: source, maxEdge: maxEdge, allowEmbedded: traits.width * traits.height > pixelLimit)
    }
}
