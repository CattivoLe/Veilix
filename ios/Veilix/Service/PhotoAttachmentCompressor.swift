//
//  PhotoAttachmentCompressor.swift
//  Veilix
//
//  Turns a photo from the gallery into a small JPEG that fits inside a carrier
//  image. The result never carries the source's metadata: EXIF, GPS, XMP and
//  IPTC would tell whoever extracts the photo where and when it was taken.
//  Orientation is applied to the pixels, so nothing about the picture depends
//  on a metadata flag.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated struct PhotoCompressionSettings: Equatable, Hashable, Sendable {
    /// Long edge of the result in pixels. Never larger than the source.
    var maxEdge: Int
    /// JPEG quality in percent.
    var quality: Int

    static let edgePresets = [640, 1024, 1600, 2048]
    static let qualityRange = 30...95
    static let qualityStep = 5

    static let `default` = PhotoCompressionSettings(maxEdge: 1024, quality: 70)
    static let minimum = PhotoCompressionSettings(maxEdge: 640, quality: 30)

    init(maxEdge: Int, quality: Int) {
        self.maxEdge = maxEdge
        self.quality = quality
    }

    /// Values read back from settings; anything that isn't a valid choice
    /// falls back to the default for that field.
    init(storedEdge: Int, storedQuality: Int) {
        maxEdge = Self.edgePresets.contains(storedEdge) ? storedEdge : Self.default.maxEdge
        let validQuality = Self.qualityRange.contains(storedQuality)
            && (storedQuality - Self.qualityRange.lowerBound) % Self.qualityStep == 0
        quality = validQuality ? storedQuality : Self.default.quality
    }
}

nonisolated enum PhotoAttachmentCompressor {
    /// Name the photo travels under. A gallery name such as `IMG_4821.HEIC`
    /// could hint at the device or the date, so it's never used.
    static let fileName = "photo.jpg"

    enum Failure: Error, Equatable {
        case unreadableSource
        case encodingFailed
    }

    /// Bytes the photo adds on top of its JPEG data: the file envelope (kind,
    /// name length, name) and, with a password, the AEAD tag. Compression is
    /// switched off for photos, so nothing else changes the size.
    static func overhead(requiresPassword: Bool) -> Int {
        1 + 1 + fileName.utf8.count + (requiresPassword ? 16 : 0)
    }

    // MARK: - Compression

    static func compress(_ source: Data, settings: PhotoCompressionSettings) throws -> Data {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard
            let imageSource = CGImageSourceCreateWithData(source as CFData, sourceOptions),
            CGImageSourceGetCount(imageSource) > 0
        else {
            throw Failure.unreadableSource
        }

        // Decoding straight to the target size keeps a 48 MP photo from ever
        // being expanded into memory at full resolution.
        var edge = settings.maxEdge
        if let longEdge = longEdge(of: imageSource) {
            edge = min(edge, longEdge)
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: edge,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard
            let decoded = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbnailOptions as CFDictionary),
            let flattened = flattenedSRGB(decoded)
        else {
            throw Failure.unreadableSource
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw Failure.encodingFailed
        }
        // Only the quality: no properties of the source are copied over.
        let properties = [
            kCGImageDestinationLossyCompressionQuality: Double(settings.quality) / 100,
        ] as CFDictionary
        CGImageDestinationAddImage(destination, flattened, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw Failure.encodingFailed
        }
        return output as Data
    }

    // MARK: - Fitting

    struct Fit: Equatable, Sendable {
        let settings: PhotoCompressionSettings
        let data: Data
    }

    /// Picks the largest preset (from `current` down) and, within it, the
    /// highest quality (up to `current.quality`) whose JPEG is at most the
    /// target. The target is `preferredLimit` when even the minimum settings
    /// fit in it, otherwise `limit`. Limits count JPEG bytes. Returns nil when
    /// nothing fits in `limit`.
    static func fit(
        _ source: Data,
        from current: PhotoCompressionSettings,
        preferredLimit: Int?,
        limit: Int,
        encode: (Data, PhotoCompressionSettings) throws -> Data = { try compress($0, settings: $1) }
    ) rethrows -> Fit? {
        let minimum = PhotoCompressionSettings.minimum
        let smallest = try encode(source, minimum)
        guard smallest.count <= limit else { return nil }

        let target: Int
        if let preferredLimit, smallest.count <= preferredLimit {
            target = preferredLimit
        } else {
            target = limit
        }

        let edges = PhotoCompressionSettings.edgePresets
            .filter { $0 <= max(current.maxEdge, minimum.maxEdge) }
            .sorted(by: >)
        let topQuality = max(minimum.quality, min(current.quality, PhotoCompressionSettings.qualityRange.upperBound))
        let steps = (topQuality - minimum.quality) / PhotoCompressionSettings.qualityStep

        for edge in edges {
            // Largest step index whose result fits; binary search over 0...steps.
            var low = 0
            var high = steps
            var best: Fit?
            while low <= high {
                let mid = (low + high) / 2
                let settings = PhotoCompressionSettings(
                    maxEdge: edge,
                    quality: minimum.quality + mid * PhotoCompressionSettings.qualityStep
                )
                let data = settings == minimum ? smallest : try encode(source, settings)
                if data.count <= target {
                    best = Fit(settings: settings, data: data)
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            if let best { return best }
        }
        // The minimum always fits the limit, and it's the last thing tried, so
        // this is only reached when the preferred target was chosen wrongly.
        return Fit(settings: minimum, data: smallest)
    }

    // MARK: - Helpers

    private static func longEdge(of source: CGImageSource) -> Int? {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else {
            return nil
        }
        return max(width, height)
    }

    /// Opaque sRGB copy on white: JPEG has no alpha, and a transparent PNG
    /// would otherwise turn black.
    private static func flattenedSRGB(_ image: CGImage) -> CGImage? {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else {
            return nil
        }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(image, in: rect)
        return context.makeImage()
    }
}
