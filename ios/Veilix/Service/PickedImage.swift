//
//  PickedImage.swift
//  Veilix
//
//  An image together with what we know about its file. Hidden data lives in the
//  exact pixel values, so a lossy format can't hold it: seeing one means any
//  message that was in the image is already gone. That is usually what happens
//  when a messenger recompresses an image sent as a photo, and it's worth saying
//  so instead of letting the user guess at passwords.
//

import ImageIO
import UIKit

nonisolated enum ImageSourceFormat: Equatable, Sendable {
    case png
    case jpeg
    case heif
    case lossyWebP
    case gif
    /// Just taken with the camera, so there can't be anything in it.
    case camera
    /// Lossless formats we don't single out, or no file bytes to look at.
    case unknown

    init(sniffing data: Data) {
        let bytes = Array(data.prefix(16))
        func matches(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            offset + signature.count <= bytes.count
                && Array(bytes[offset..<(offset + signature.count)]) == signature
        }
        func matches(_ text: String, at offset: Int = 0) -> Bool {
            matches(Array(text.utf8), at: offset)
        }

        if matches([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            self = .png
        } else if matches([0xFF, 0xD8, 0xFF]) {
            self = .jpeg
        } else if matches("GIF8") {
            self = .gif
        } else if matches("RIFF"), matches("WEBP", at: 8), matches("VP8 ", at: 12) {
            self = .lossyWebP
        } else if matches("ftyp", at: 4),
                  ["heic", "heix", "hevc", "hevx", "mif1", "msf1"].contains(where: { matches($0, at: 8) }) {
            self = .heif
        } else {
            self = .unknown
        }
    }

    /// Whether the pixels could still hold a payload.
    var canCarryData: Bool {
        switch self {
        case .png, .unknown:
            return true
        case .jpeg, .heif, .lossyWebP, .gif, .camera:
            return false
        }
    }

    /// Format name for messages explaining why the data can't be there.
    var lossyName: String? {
        switch self {
        case .jpeg:      return "JPEG"
        case .heif:      return "HEIC"
        case .lossyWebP: return "WebP"
        case .gif:       return "GIF"
        case .png, .camera, .unknown: return nil
        }
    }
}

struct PickedImage: @unchecked Sendable {
    let image: UIImage
    let format: ImageSourceFormat

    nonisolated init(image: UIImage, format: ImageSourceFormat) {
        self.image = image
        self.format = format
    }

    /// Accepts an image file, or a ZIP with a PNG inside.
    nonisolated init?(data: Data) {
        guard
            let imageData = Self.imageData(from: data),
            let image = UIImage(data: imageData)
        else {
            return nil
        }
        self.init(image: image, format: ImageSourceFormat(sniffing: imageData))
    }

    /// The image file itself, taken out of its archive if it came in one.
    nonisolated static func imageData(from data: Data) -> Data? {
        ZipArchive.isArchive(data) ? ZipArchive.firstPNG(in: data) : data
    }

    /// Width × height from the file's header, without decoding the image.
    nonisolated static func pixelCount(of data: Data) -> Int? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else {
            return nil
        }
        return width * height
    }
}
