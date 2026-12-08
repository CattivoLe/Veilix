//
//  AudioNoteCompactor.swift
//  Veilix
//
//  Repacks a fresh recording before it is hidden. System encoders leave an
//  empty placeholder box in the file (about 31 KB from AVAudioRecorder, which
//  with a password is a quarter of what a 2048 px carrier holds unnoticed),
//  and the movie header records when the note was made. The result is
//  `ftyp` + `moov` + `mdat` with no free space, no user data and zeroed
//  timestamps; chunk offsets are moved to where the sound data now starts.
//  Anything unexpected returns the input unchanged, so a recording is never
//  lost to repacking.
//

import Foundation

nonisolated enum AudioNoteCompactor {
    /// Boxes dropped wherever they appear on the way down to the sample table.
    private static let droppedTypes: Set<String> = ["free", "skip", "wide", "uuid", "udta", "meta"]
    /// Containers walked to reach the boxes that change.
    private static let containerTypes: Set<String> = ["moov", "trak", "mdia", "minf", "stbl"]
    /// Full boxes whose creation and modification times are zeroed.
    private static let timedTypes: Set<String> = ["mvhd", "tkhd", "mdhd"]

    private struct Unsupported: Error {}

    static func compact(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        var budget = MP4BoxReader.maxBoxes
        guard
            let top = MP4BoxReader.boxes(in: bytes, range: 0..<bytes.count, budget: &budget),
            let ftyp = top.first, ftyp.type == "ftyp"
        else {
            return data
        }
        let movies = top.filter { $0.type == "moov" }
        let mediaData = top.filter { $0.type == "mdat" }
        guard movies.count == 1, mediaData.count == 1 else { return data }
        let mdat = mediaData[0]

        do {
            // Rebuilding doesn't change any box size, so the new movie box can
            // be measured with the offsets still unshifted.
            let draft = try rebuild(movies[0], bytes: bytes, shift: 0, mdat: mdat, budget: &budget)
            let newDataStart = ftyp.size + draft.count + mdat.headerSize
            let shift = newDataStart - mdat.payloadStart
            var rebuildBudget = MP4BoxReader.maxBoxes
            let movie = try rebuild(movies[0], bytes: bytes, shift: shift, mdat: mdat, budget: &rebuildBudget)
            guard movie.count == draft.count else { return data }

            var out = Data(capacity: ftyp.size + movie.count + mdat.size)
            out.append(contentsOf: bytes[ftyp.start..<ftyp.end])
            out.append(contentsOf: movie)
            out.append(contentsOf: bytes[mdat.start..<mdat.end])
            return out
        } catch {
            return data
        }
    }

    private static func rebuild(
        _ box: MP4Box,
        bytes: [UInt8],
        shift: Int,
        mdat: MP4Box,
        budget: inout Int
    ) throws -> [UInt8] {
        if containerTypes.contains(box.type) {
            guard let children = MP4BoxReader.children(of: box, in: bytes, budget: &budget) else {
                throw Unsupported()
            }
            var payload: [UInt8] = []
            for child in children where !droppedTypes.contains(child.type) {
                payload += try rebuild(child, bytes: bytes, shift: shift, mdat: mdat, budget: &budget)
            }
            return header(type: box.type, payloadSize: payload.count) + payload
        }

        var copy = Array(bytes[box.start..<box.end])
        let payload = box.headerSize
        switch box.type {
        case _ where timedTypes.contains(box.type):
            guard copy.count >= payload + 4 else { throw Unsupported() }
            let fieldSize = copy[payload] == 1 ? 8 : 4
            guard copy.count >= payload + 4 + 2 * fieldSize else { throw Unsupported() }
            for i in (payload + 4)..<(payload + 4 + 2 * fieldSize) { copy[i] = 0 }
        case "stco", "co64":
            let width = box.type == "stco" ? 4 : 8
            guard copy.count >= payload + 8 else { throw Unsupported() }
            let count = Int(MP4BoxReader.readUInt32(copy, at: payload + 4))
            guard count <= (copy.count - payload - 8) / width else { throw Unsupported() }
            for index in 0..<count {
                let at = payload + 8 + index * width
                let old = width == 4
                    ? Int(MP4BoxReader.readUInt32(copy, at: at))
                    : Int(clamping: MP4BoxReader.readUInt64(copy, at: at))
                guard old >= mdat.payloadStart, old < mdat.end else { throw Unsupported() }
                let new = old + shift
                if width == 4 {
                    guard new >= 0, new <= Int(UInt32.max) else { throw Unsupported() }
                    write(UInt64(new), width: 4, into: &copy, at: at)
                } else {
                    guard new >= 0 else { throw Unsupported() }
                    write(UInt64(new), width: 8, into: &copy, at: at)
                }
            }
        default:
            break
        }
        return copy
    }

    private static func header(type: String, payloadSize: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 8)
        write(UInt64(payloadSize + 8), width: 4, into: &out, at: 0)
        out.replaceSubrange(4..<8, with: Array(type.utf8.prefix(4)))
        return out
    }

    private static func write(_ value: UInt64, width: Int, into bytes: inout [UInt8], at offset: Int) {
        for i in 0..<width {
            bytes[offset + i] = UInt8(truncatingIfNeeded: value >> UInt64(8 * (width - 1 - i)))
        }
    }
}
