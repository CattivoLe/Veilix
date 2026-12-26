//
//  MetadataStripper.swift
//  Veilix
//
//  Removes everything a photo file says about itself without touching the
//  compressed picture. JPEG, PNG, WebP, GIF and HEIF are containers: the picture is
//  one part, and the metadata sits next to it in parts of its own. Rebuilding
//  the container keeps the exact pixels and needs almost no memory, which
//  matters in an extension that couldn't decode a 48 MP photo.
//
//  Only parts known to be needed for display are copied (an allow list), so an
//  unfamiliar part is dropped rather than passed on. The one thing carried over
//  from the metadata is the orientation flag, because without it a photo would
//  turn on its side.
//

import Foundation

nonisolated enum MetadataStripper {
    enum Failure: Error, Equatable {
        /// Not a container handled here, or it uses a feature that can't be
        /// rewritten safely. The photo has to be re-encoded.
        case unsupported
        /// The file contradicts itself.
        case malformed
    }

    enum Container: Equatable, Sendable {
        case jpeg, png, webp, gif, heic, avif

        var fileExtension: String {
            switch self {
            case .jpeg: return "jpg"
            case .png:  return "png"
            case .webp: return "webp"
            case .gif:  return "gif"
            case .heic: return "heic"
            case .avif: return "avif"
            }
        }
    }

    struct Output: Equatable, Sendable {
        let data: Data
        let container: Container
        /// Something other than the picture was left out.
        let removedAnything: Bool
        /// Part of that isn't EXIF, whose fields can be read and shown: a
        /// thumbnail, a comment, a motion photo's video.
        let removedMoreThanEXIF: Bool
    }

    /// `orientation` is the EXIF value (1–8) the picture is displayed with.
    /// HEIF keeps it in the picture's own properties, so there it's ignored.
    /// `profile` is an ICC profile for a JPEG that has none of its own because
    /// its EXIF named the color space instead.
    static func strip(_ data: Data, orientation: Int, profile: Data? = nil) throws -> Output {
        guard let container = container(of: data) else { throw Failure.unsupported }
        let exif = (2...8).contains(orientation) ? orientationTIFF(orientation) : nil
        return try data.withUnsafeBytes { bytes in
            switch container {
            case .jpeg:        return try stripJPEG(bytes, exif: exif, profile: profile)
            case .png:         return try stripPNG(bytes, exif: exif)
            case .webp:        return try stripWebP(bytes, exif: exif)
            case .gif:         return try stripGIF(bytes)
            case .heic, .avif: return try HEIFStripper.strip(bytes, container: container)
            }
        }
    }

    static func container(of data: Data) -> Container? {
        let head = Array(data.prefix(12))
        func matches(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            offset + signature.count <= head.count
                && Array(head[offset..<(offset + signature.count)]) == signature
        }
        if matches([0xFF, 0xD8, 0xFF]) { return .jpeg }
        if matches([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if matches(Array("GIF87a".utf8)) || matches(Array("GIF89a".utf8)) { return .gif }
        if matches(Array("RIFF".utf8)), matches(Array("WEBP".utf8), at: 8) { return .webp }
        if matches(Array("ftyp".utf8), at: 4) {
            let brand = String(decoding: head.dropFirst(8), as: UTF8.self)
            if ["avif", "avis"].contains(brand) { return .avif }
            if ["heic", "heix", "heim", "heis", "mif1", "msf1", "mif2", "hevc", "hevx"].contains(brand) { return .heic }
        }
        return nil
    }

    /// The smallest EXIF there is: one IFD with one tag, Orientation.
    private static func orientationTIFF(_ orientation: Int) -> [UInt8] {
        [
            0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // big-endian TIFF header
            0x00, 0x01,                                     // one entry
            0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, SHORT, count 1
            0x00, UInt8(orientation), 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,                         // no next IFD
        ]
    }

    // MARK: - JPEG

    private static func stripJPEG(_ bytes: UnsafeRawBufferPointer, exif: [UInt8]?, profile: Data?) throws -> Output {
        var out = Data(capacity: bytes.count)
        out.append(contentsOf: [0xFF, 0xD8])
        var removed = false
        var removedOther = false
        var orientationWritten = exif == nil
        var sawScan = false
        var position = 2

        func segment(_ marker: UInt8, _ payload: [UInt8]) -> [UInt8] {
            let length = payload.count + 2
            return [0xFF, marker, UInt8(length >> 8), UInt8(length & 0xFF)] + payload
        }
        func writeOrientation() {
            guard !orientationWritten, let exif else { return }
            orientationWritten = true
            out.append(contentsOf: segment(0xE1, Array("Exif\0\0".utf8) + exif))
        }
        var pendingProfile = profile
        func writeProfile() {
            guard let profile = pendingProfile else { return }
            pendingProfile = nil
            // A segment holds at most 64 KB, so a profile may need several.
            let partSize = 65_519
            let parts = stride(from: 0, to: profile.count, by: partSize).map { profile.dropFirst($0).prefix(partSize) }
            guard (1...255).contains(parts.count) else { return }
            for (index, part) in parts.enumerated() {
                let header = Array("ICC_PROFILE\0".utf8) + [UInt8(index + 1), UInt8(parts.count)]
                out.append(contentsOf: segment(0xE2, header + Array(part)))
            }
        }

        while true {
            guard position + 1 < bytes.count else {
                // A file cut short after its picture data still displays.
                guard sawScan else { throw Failure.malformed }
                break
            }
            guard bytes[position] == 0xFF else { throw Failure.malformed }
            let marker = bytes[position + 1]
            if marker == 0xFF { // fill byte
                position += 1
                continue
            }
            if marker == 0xD9 {
                position += 2
                break
            }
            if marker == 0x01 || (0xD0...0xD7).contains(marker) {
                position += 2
                continue
            }

            guard position + 4 <= bytes.count else { throw Failure.malformed }
            let length = Int(bytes[position + 2]) << 8 | Int(bytes[position + 3])
            let end = position + 2 + length
            guard length >= 2, end <= bytes.count else { throw Failure.malformed }
            let payload = bytes[(position + 4)..<end]

            switch marker {
            case 0xE0 where payload.starts(with: "JFIF\0".utf8) && payload.count >= 14:
                // Version, density units and density, but no thumbnail.
                out.append(contentsOf: segment(0xE0, Array(payload.prefix(12)) + [0, 0]))
                if payload.count > 14 { removedOther = true }

            case 0xE2 where payload.starts(with: "ICC_PROFILE\0".utf8):
                pendingProfile = nil
                writeOrientation()
                out.append(contentsOf: bytes[position..<end])

            case 0xEE where payload.starts(with: "Adobe".utf8) && payload.count >= 12:
                // Tells how the color channels are stored.
                writeOrientation()
                out.append(contentsOf: segment(0xEE, Array(payload.prefix(12))))
                if payload.count > 12 { removedOther = true }

            case 0xE0...0xEF, 0xFE:
                // The orientation written by an earlier cleaning isn't a find.
                let isOwn = marker == 0xE1 && exif.map { payload.elementsEqual(Array("Exif\0\0".utf8) + $0) } == true
                if !isOwn { removed = true }
                if marker != 0xE1 { removedOther = true }

            case 0xC0...0xCF, 0xDB, 0xDC, 0xDD:
                writeOrientation()
                out.append(contentsOf: bytes[position..<end])

            case 0xDA:
                writeOrientation()
                writeProfile()
                sawScan = true
                let scanEnd = endOfScan(bytes, from: end)
                out.append(contentsOf: bytes[position..<scanEnd])
                position = scanEnd
                continue

            default:
                throw Failure.unsupported
            }
            position = end
        }

        guard sawScan else { throw Failure.malformed }
        out.append(contentsOf: [0xFF, 0xD9])
        // Extra pictures, a motion photo's video and the like.
        if position < bytes.count { removedOther = true }
        return Output(
            data: out, container: .jpeg,
            removedAnything: removed || removedOther, removedMoreThanEXIF: removedOther
        )
    }

    /// Position of the marker that follows the compressed data.
    private static func endOfScan(_ bytes: UnsafeRawBufferPointer, from start: Int) -> Int {
        guard let base = bytes.baseAddress else { return start }
        var position = start
        while position < bytes.count {
            guard let hit = memchr(base + position, 0xFF, bytes.count - position) else { return bytes.count }
            position = UnsafeRawPointer(hit) - base
            guard position + 1 < bytes.count else { return bytes.count }
            let next = bytes[position + 1]
            // A stuffed zero and restart markers belong to the data.
            if next == 0x00 || (0xD0...0xD7).contains(next) {
                position += 2
            } else {
                return position
            }
        }
        return bytes.count
    }

    // MARK: - PNG

    private static let pngDisplayChunks: Set<String> = [
        "IHDR", "PLTE", "IDAT", "IEND", "tRNS",
        "gAMA", "cHRM", "sRGB", "iCCP", "cICP", "mDCV", "mDCv", "cLLI", "cLLi",
        "sBIT", "bKGD", "pHYs",
        "acTL", "fcTL", "fdAT",
        "CgBI",
    ]
    /// Decoding hints that say nothing about the photo. Dropped, but not worth
    /// reporting as something found.
    private static let pngNeutralChunks: Set<String> = ["iDOT", "sPLT", "hIST"]

    private static func stripPNG(_ bytes: UnsafeRawBufferPointer, exif: [UInt8]?) throws -> Output {
        var out = Data(capacity: bytes.count)
        out.append(contentsOf: bytes[0..<8])
        var reader = ByteReader(bytes, from: 8)
        var removed = false
        var removedOther = false
        var orientationWritten = exif == nil
        var isFirst = true

        while true {
            let start = reader.position
            let length = Int(try reader.uint32())
            let type = try reader.fourCC()
            try reader.skip(length + 4)

            if isFirst, type != "IHDR", type != "CgBI" { throw Failure.malformed }
            isFirst = false

            if type == "IDAT", !orientationWritten, let exif {
                orientationWritten = true
                let typed = Data("eXIf".utf8) + Data(exif)
                out.appendUInt(exif.count, bytes: 4)
                out.append(typed)
                out.appendUInt(Int(CRC32.checksum(typed)), bytes: 4)
            }
            if pngDisplayChunks.contains(type) {
                out.append(contentsOf: bytes[start..<reader.position])
            } else if type.utf8.first.map({ $0 & 0x20 == 0 }) == true {
                // An uppercase first letter marks a chunk needed for decoding.
                throw Failure.unsupported
            } else if !pngNeutralChunks.contains(type) {
                let isOwn = type == "eXIf" && exif.map { bytes[(start + 8)..<(start + 8 + length)].elementsEqual($0) } == true
                if !isOwn { removed = true }
                if type != "eXIf" { removedOther = true }
            }
            if type == "IEND" { break }
        }
        if reader.position < bytes.count { removedOther = true }
        return Output(
            data: out, container: .png,
            removedAnything: removed || removedOther, removedMoreThanEXIF: removedOther
        )
    }

    // MARK: - WebP

    private static func stripWebP(_ bytes: UnsafeRawBufferPointer, exif: [UInt8]?) throws -> Output {
        var reader = ByteReader(bytes, from: 12)
        let declaredEnd = 8 + (Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24)
        guard declaredEnd <= bytes.count + 1 else { throw Failure.malformed }
        let end = min(declaredEnd, bytes.count)

        var body = Data(capacity: bytes.count)
        var flagsOffset: Int?
        var removed = false
        var removedOther = declaredEnd < bytes.count
        var sawPicture = false

        while reader.position + 8 <= end {
            let start = reader.position
            let type = try reader.fourCC()
            let length = Int(try reader.uint32LittleEndian())
            try reader.skip(length)
            if length % 2 == 1, reader.position < bytes.count { try reader.skip(1) }

            switch type {
            case "VP8X":
                guard length >= 10, flagsOffset == nil else { throw Failure.malformed }
                flagsOffset = body.count + 8
                body.append(contentsOf: bytes[start..<reader.position])
            case "VP8 ", "VP8L", "ANMF":
                sawPicture = true
                body.append(contentsOf: bytes[start..<reader.position])
            case "ICCP", "ALPH", "ANIM":
                body.append(contentsOf: bytes[start..<reader.position])
            default:
                let isOwn = type == "EXIF" && exif.map { bytes[(start + 8)..<(start + 8 + length)].elementsEqual($0) } == true
                if !isOwn { removed = true }
                if type != "EXIF" { removedOther = true }
            }
        }
        guard sawPicture else { throw Failure.malformed }

        if let flagsOffset {
            let hasEXIF: UInt8 = 0x08, hasXMP: UInt8 = 0x04
            body[flagsOffset] &= ~(hasEXIF | hasXMP)
            if let exif {
                body[flagsOffset] |= hasEXIF
                body.append(contentsOf: "EXIF".utf8)
                body.append(contentsOf: [UInt8(exif.count), 0, 0, 0])
                body.append(contentsOf: exif)
            }
        } else if exif != nil {
            // The plain layout has nowhere to put the flag.
            throw Failure.unsupported
        }

        var out = Data("RIFF".utf8)
        let size = UInt32(body.count + 4)
        withUnsafeBytes(of: size.littleEndian) { out.append(contentsOf: $0) }
        out.append(contentsOf: "WEBP".utf8)
        out.append(body)
        return Output(
            data: out, container: .webp,
            removedAnything: removed || removedOther, removedMoreThanEXIF: removedOther
        )
    }

    // MARK: - GIF

    /// Application blocks that make an animation repeat or name its colors.
    private static let gifDisplayApplications: Set<String> = ["NETSCAPE2.0", "ANIMEXTS1.0", "ICCRGBG1012"]

    private static func stripGIF(_ bytes: UnsafeRawBufferPointer) throws -> Output {
        var reader = ByteReader(bytes, from: 6)
        func skipColorTable(_ flags: UInt8) throws {
            if flags & 0x80 != 0 { try reader.skip(3 << (Int(flags & 0x07) + 1)) }
        }
        func skipSubBlocks() throws {
            while case let size = try reader.uint8(), size > 0 { try reader.skip(Int(size)) }
        }

        try reader.skip(4)
        let screenFlags = try reader.uint8()
        try reader.skip(2)
        try skipColorTable(screenFlags)
        var out = Data(capacity: bytes.count)
        out.append(contentsOf: bytes[0..<reader.position])

        var removed = false
        var sawPicture = false
        blocks: while true {
            let start = reader.position
            var isKept = true
            switch try reader.uint8() {
            case 0x3B: // end of file
                out.append(0x3B)
                break blocks
            case 0x2C: // a frame
                sawPicture = true
                try reader.skip(8)
                try skipColorTable(try reader.uint8())
                try reader.skip(1)
                try skipSubBlocks()
            case 0x21:
                switch try reader.uint8() {
                case 0xF9: // timing and transparency of the next frame
                    try skipSubBlocks()
                case 0xFF:
                    let nameStart = reader.position + 1
                    let nameLength = Int(try reader.uint8())
                    try reader.skip(nameLength)
                    let name = String(decoding: bytes[nameStart..<(nameStart + nameLength)], as: UTF8.self)
                    isKept = gifDisplayApplications.contains(name)
                    try skipSubBlocks()
                default: // comments, captions
                    isKept = false
                    try skipSubBlocks()
                }
            default:
                throw Failure.malformed
            }
            if isKept {
                out.append(contentsOf: bytes[start..<reader.position])
            } else {
                removed = true
            }
        }
        guard sawPicture else { throw Failure.malformed }
        if reader.position < bytes.count { removed = true }
        return Output(data: out, container: .gif, removedAnything: removed, removedMoreThanEXIF: removed)
    }
}

// MARK: - Reading and writing bytes

/// Big-endian reader that throws instead of running past the end.
nonisolated struct ByteReader {
    private let bytes: UnsafeRawBufferPointer
    private(set) var position: Int
    let end: Int

    init(_ bytes: UnsafeRawBufferPointer, from start: Int = 0, to end: Int? = nil) {
        self.bytes = bytes
        position = start
        self.end = min(end ?? bytes.count, bytes.count)
    }

    var isAtEnd: Bool { position >= end }

    mutating func skip(_ count: Int) throws {
        guard count >= 0, count <= end - position else { throw MetadataStripper.Failure.malformed }
        position += count
    }

    /// Unsigned integer of 0, 1, 2, 4 or 8 bytes. HEIF field sizes vary.
    mutating func uint(_ size: Int) throws -> UInt64 {
        let start = position
        try skip(size)
        var value: UInt64 = 0
        for offset in 0..<size { value = value << 8 | UInt64(bytes[start + offset]) }
        return value
    }

    mutating func uint8() throws -> UInt8 { UInt8(try uint(1)) }
    mutating func uint16() throws -> UInt16 { UInt16(try uint(2)) }
    mutating func uint32() throws -> UInt32 { UInt32(try uint(4)) }

    mutating func uint32LittleEndian() throws -> UInt32 { try uint32().byteSwapped }

    mutating func fourCC() throws -> String {
        let start = position
        try skip(4)
        // Latin-1, so any four bytes give four characters.
        return String(String.UnicodeScalarView(bytes[start..<(start + 4)].map { Unicode.Scalar($0) }))
    }
}

nonisolated extension Data {
    /// Appends the low `count` bytes of `value`, big-endian.
    mutating func appendUInt(_ value: Int, bytes count: Int) {
        for shift in stride(from: (count - 1) * 8, through: 0, by: -8) {
            append(UInt8(truncatingIfNeeded: value >> shift))
        }
    }
}
