//
//  AudioNoteFormat.swift
//  Veilix
//
//  Recognizes a voice note among extracted files. The bytes are untrusted, so
//  the type comes from the MP4 box structure, never from the stored name, and
//  the walk is bounded: box sizes must line up exactly and the number of boxes
//  read is capped, so a hostile file can't keep the CPU busy or send a read
//  past the end.
//

import Foundation

/// One ISO BMFF box inside a byte array. Offsets are absolute.
nonisolated struct MP4Box: Equatable, Sendable {
    let type: String
    let start: Int
    let headerSize: Int
    let size: Int

    var payloadStart: Int { start + headerSize }
    var end: Int { start + size }
}

nonisolated enum MP4BoxReader {
    /// Upper bound on boxes read for one file.
    static let maxBoxes = 4096

    /// Boxes that exactly tile `range`, or nil when a size is broken or the
    /// box budget runs out. A size of 0 means "to the end of the range" and 1
    /// means a 64-bit size follows the type.
    static func boxes(in bytes: [UInt8], range: Range<Int>, budget: inout Int) -> [MP4Box]? {
        guard range.lowerBound >= 0, range.upperBound <= bytes.count else { return nil }
        var result: [MP4Box] = []
        var offset = range.lowerBound
        while offset < range.upperBound {
            budget -= 1
            guard budget >= 0, range.upperBound - offset >= 8 else { return nil }
            let size32 = readUInt32(bytes, at: offset)
            let type = fourCC(bytes, at: offset + 4)
            var headerSize = 8
            var size: Int
            switch size32 {
            case 0:
                size = range.upperBound - offset
            case 1:
                guard range.upperBound - offset >= 16 else { return nil }
                let size64 = readUInt64(bytes, at: offset + 8)
                guard size64 <= UInt64(Int.max) else { return nil }
                size = Int(size64)
                headerSize = 16
            default:
                size = Int(size32)
            }
            guard size >= headerSize, size <= range.upperBound - offset else { return nil }
            result.append(MP4Box(type: type, start: offset, headerSize: headerSize, size: size))
            offset += size
        }
        return result
    }

    static func children(of box: MP4Box, in bytes: [UInt8], budget: inout Int) -> [MP4Box]? {
        boxes(in: bytes, range: box.payloadStart..<box.end, budget: &budget)
    }

    static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func readUInt64(_ bytes: [UInt8], at offset: Int) -> UInt64 {
        bytes[offset..<offset + 8].reduce(0) { $0 << 8 | UInt64($1) }
    }

    static func fourCC(_ bytes: [UInt8], at offset: Int) -> String {
        String(decoding: bytes[offset..<offset + 4], as: UTF8.self)
    }
}

nonisolated enum AudioNoteFormat {
    /// True for an MP4 file (`.m4a`) with at least one sound track and no
    /// video track. The brand isn't checked: iOS writes `M4A `, Android `mp42`.
    static func isAudioNote(_ data: Data) -> Bool {
        let bytes = [UInt8](data)
        var budget = MP4BoxReader.maxBoxes
        guard
            let top = MP4BoxReader.boxes(in: bytes, range: 0..<bytes.count, budget: &budget),
            top.first?.type == "ftyp"
        else {
            return false
        }
        let movies = top.filter { $0.type == "moov" }
        guard movies.count == 1, let handlers = handlerTypes(in: movies[0], bytes: bytes, budget: &budget) else {
            return false
        }
        return handlers.contains("soun") && !handlers.contains("vide")
    }

    /// `handler_type` of every track: moov → trak → mdia → hdlr.
    private static func handlerTypes(in moov: MP4Box, bytes: [UInt8], budget: inout Int) -> [String]? {
        guard let tracks = MP4BoxReader.children(of: moov, in: bytes, budget: &budget) else { return nil }
        var handlers: [String] = []
        for track in tracks where track.type == "trak" {
            guard let trackChildren = MP4BoxReader.children(of: track, in: bytes, budget: &budget) else { return nil }
            for media in trackChildren where media.type == "mdia" {
                guard let mediaChildren = MP4BoxReader.children(of: media, in: bytes, budget: &budget) else { return nil }
                for handler in mediaChildren where handler.type == "hdlr" {
                    // Full box: version and flags (4), pre_defined (4), handler_type (4).
                    guard handler.size - handler.headerSize >= 12 else { return nil }
                    handlers.append(MP4BoxReader.fourCC(bytes, at: handler.payloadStart + 8))
                }
            }
        }
        return handlers
    }
}
