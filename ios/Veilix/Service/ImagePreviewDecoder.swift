//
//  ImagePreviewDecoder.swift
//  Veilix
//
//  Preview of an image that came out of a carrier. Its bytes are untrusted:
//  the type is decided by the signature, never by the stored file name, and
//  the size is read from the header before anything is decoded, so a small
//  file claiming gigapixel dimensions can't exhaust memory.
//

import CoreGraphics
import Foundation
import ImageIO

nonisolated enum ImagePreviewDecoder {
    /// Larger images are shown as plain files.
    static let maxPixels = 40_000_000

    /// Long edge of previews in the app and in the share extension, which has
    /// a much tighter memory limit.
    static let appMaxEdge = 2048
    static let extensionMaxEdge = 1024

    static func isPreviewableFormat(_ data: Data) -> Bool {
        switch ImageSourceFormat(sniffing: data) {
        case .jpeg, .png, .heif, .lossyWebP:
            return true
        case .gif, .camera:
            return false
        case .unknown:
            return isWebP(data)
        }
    }

    /// Decoded preview no larger than `maxEdge`, or nil when the data isn't an
    /// image we preview, is too large, or doesn't decode.
    static func thumbnail(of data: Data, maxEdge: Int) -> CGImage? {
        guard
            isPreviewableFormat(data),
            let pixels = PickedImage.pixelCount(of: data),
            pixels > 0, pixels <= maxPixels,
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// `RIFF....WEBP`, lossy or lossless (`ImageSourceFormat` singles out only
    /// lossy WebP, because that's what matters for a carrier).
    private static func isWebP(_ data: Data) -> Bool {
        let bytes = Array(data.prefix(12))
        return bytes.count == 12
            && Array(bytes[0..<4]) == Array("RIFF".utf8)
            && Array(bytes[8..<12]) == Array("WEBP".utf8)
    }
}
