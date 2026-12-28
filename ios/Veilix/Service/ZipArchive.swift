//
//  ZipArchive.swift
//  Veilix
//
//  Messengers recompress images but deliver other files untouched, so a ZIP gets
//  the PNG through intact. PNG data barely compresses further, which makes plain
//  storage the right choice for writing and keeps this small. Reading also
//  handles DEFLATE, for archives made elsewhere.
//
//  Archives arrive from other people, so every offset is treated as untrusted.
//

import Foundation

nonisolated enum ZipArchive {
    private static let localHeaderSignature: UInt32 = 0x0403_4B50
    private static let centralHeaderSignature: UInt32 = 0x0201_4B50
    private static let endRecordSignature: UInt32 = 0x0605_4B50
    private static let endRecordSize = 22
    private static let maxCommentSize = 0xFFFF
    /// Enough for a PNG plus the extras macOS adds. Bounds the work a hostile
    /// archive can cause.
    private static let maxEntries = 64

    private static let methodStored: UInt16 = 0
    private static let methodDeflate: UInt16 = 8

    static func isArchive(_ data: Data) -> Bool {
        data.prefix(4).elementsEqual([0x50, 0x4B, 0x03, 0x04])
    }

    // MARK: - Writing

    /// An archive holding one stored file. Timestamps are fixed at the format's
    /// earliest date, so the file doesn't record when it was made.
    static func makeStored(fileName: String, contents: Data) -> Data? {
        let name = Data(fileName.utf8)
        guard name.count <= Int(UInt16.max), contents.count < Int(UInt32.max) else { return nil }

        let version: UInt16 = 20
        let utf8NameFlag: UInt16 = 0x0800
        let dosTime: UInt16 = 0
        let dosDate: UInt16 = 0x0021 // 1980-01-01
        let crc = CRC32.checksum(contents)
        let size = UInt32(contents.count)

        var shared = Writer()
        shared.append(version)
        shared.append(utf8NameFlag)
        shared.append(methodStored)
        shared.append(dosTime)
        shared.append(dosDate)
        shared.append(crc)
        shared.append(size)
        shared.append(size)
        shared.append(UInt16(name.count))

        var archive = Writer()
        archive.append(localHeaderSignature)
        archive.data.append(shared.data)
        archive.append(UInt16(0)) // extra field length
        archive.data.append(name)
        archive.data.append(contents)

        let centralOffset = archive.data.count
        guard centralOffset < Int(UInt32.max) else { return nil }

        archive.append(centralHeaderSignature)
        archive.append(version) // version made by
        archive.data.append(shared.data)
        archive.append(UInt16(0)) // extra field length
        archive.append(UInt16(0)) // comment length
        archive.append(UInt16(0)) // disk number
        archive.append(UInt16(0)) // internal attributes
        archive.append(UInt32(0)) // external attributes
        archive.append(UInt32(0)) // local header offset
        archive.data.append(name)
        let centralSize = archive.data.count - centralOffset

        archive.append(endRecordSignature)
        archive.append(UInt16(0)) // this disk
        archive.append(UInt16(0)) // disk with central directory
        archive.append(UInt16(1)) // entries on this disk
        archive.append(UInt16(1)) // entries in total
        archive.append(UInt32(centralSize))
        archive.append(UInt32(centralOffset))
        archive.append(UInt16(0)) // comment length
        return archive.data
    }

    private struct Writer {
        var data = Data()

        mutating func append(_ value: UInt16) {
            data.append(contentsOf: withUnsafeBytes(of: value.littleEndian, Array.init))
        }

        mutating func append(_ value: UInt32) {
            data.append(contentsOf: withUnsafeBytes(of: value.littleEndian, Array.init))
        }
    }

    // MARK: - Reading

    /// The first PNG with a correct checksum, or nil if there is none. Only the
    /// bytes are returned: the names inside an archive are never used as paths.
    static func firstPNG(in archive: Data) -> Data? {
        let reader = Reader(bytes: Array(archive))
        guard let end = reader.findEndRecord() else { return nil }

        guard
            let entryCount = reader.u16(end + 10),
            let centralOffset = reader.u32(end + 16)
        else {
            return nil
        }

        var position = Int(centralOffset)
        for _ in 0..<min(Int(entryCount), maxEntries) {
            guard let entry = reader.centralEntry(at: position) else { return nil }
            if let png = reader.png(from: entry) { return png }
            position = entry.nextEntry
        }
        return nil
    }

    private struct CentralEntry {
        var method: UInt16
        var crc: UInt32
        var compressedSize: Int
        var uncompressedSize: Int
        var name: ArraySlice<UInt8>
        var localOffset: Int
        var nextEntry: Int
    }

    private struct Reader {
        let bytes: [UInt8]

        func u16(_ offset: Int) -> UInt16? {
            guard offset >= 0, offset + 2 <= bytes.count else { return nil }
            return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
        }

        func u32(_ offset: Int) -> UInt32? {
            guard offset >= 0, offset + 4 <= bytes.count else { return nil }
            return UInt32(bytes[offset])
                | UInt32(bytes[offset + 1]) << 8
                | UInt32(bytes[offset + 2]) << 16
                | UInt32(bytes[offset + 3]) << 24
        }

        /// The end record sits at the end, followed only by an optional comment.
        func findEndRecord() -> Int? {
            let last = bytes.count - ZipArchive.endRecordSize
            guard last >= 0 else { return nil }
            let first = max(0, last - ZipArchive.maxCommentSize)
            for offset in stride(from: last, through: first, by: -1)
            where u32(offset) == ZipArchive.endRecordSignature {
                return offset
            }
            return nil
        }

        func centralEntry(at position: Int) -> CentralEntry? {
            guard
                u32(position) == ZipArchive.centralHeaderSignature,
                let method = u16(position + 10),
                let crc = u32(position + 16),
                let compressed = u32(position + 20),
                let uncompressed = u32(position + 24),
                let nameLength = u16(position + 28),
                let extraLength = u16(position + 30),
                let commentLength = u16(position + 32),
                let localOffset = u32(position + 42)
            else {
                return nil
            }
            let nameStart = position + 46
            let nameEnd = nameStart + Int(nameLength)
            guard nameEnd <= bytes.count else { return nil }
            return CentralEntry(
                method: method,
                crc: crc,
                compressedSize: Int(compressed),
                uncompressedSize: Int(uncompressed),
                name: bytes[nameStart..<nameEnd],
                localOffset: Int(localOffset),
                nextEntry: nameEnd + Int(extraLength) + Int(commentLength)
            )
        }

        func png(from entry: CentralEntry) -> Data? {
            guard
                String(decoding: entry.name, as: UTF8.self).lowercased().hasSuffix(".png"),
                entry.uncompressedSize <= CompressionService.maxDecompressedSize,
                u32(entry.localOffset) == ZipArchive.localHeaderSignature,
                let nameLength = u16(entry.localOffset + 26),
                let extraLength = u16(entry.localOffset + 28)
            else {
                return nil
            }
            let start = entry.localOffset + 30 + Int(nameLength) + Int(extraLength)
            let end = start + entry.compressedSize
            guard end <= bytes.count else { return nil }
            let stored = Data(bytes[start..<end])

            let contents: Data?
            switch entry.method {
            case ZipArchive.methodStored:
                contents = stored
            case ZipArchive.methodDeflate:
                contents = try? CompressionService.decompress(stored, using: .zlib)
            default:
                contents = nil
            }

            guard
                let contents,
                contents.count == entry.uncompressedSize,
                CRC32.checksum(contents) == entry.crc,
                ImageSourceFormat(sniffing: contents) == .png
            else {
                return nil
            }
            return contents
        }
    }
}
