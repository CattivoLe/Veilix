//
//  SteganographyService.swift
//  Veilix
//

import UIKit
import CryptoKit

enum SteganographyService {

    // MARK: - Public async API

    nonisolated static func encode(
        payload: Payload,
        into image: UIImage,
        options: StegoOptions
    ) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) {
            try syncEncode(payload: payload, image: image, options: options)
        }.value
    }

    nonisolated static func decode(
        from image: UIImage,
        password: String
    ) async throws -> Payload {
        try await decodeDetailed(from: image, password: password).payload
    }

    /// What was extracted, and the algorithms it was stored with. A
    /// password-protected image tells nothing about itself until it's opened,
    /// so this is the first moment those are known.
    struct Decoded: Sendable {
        var payload: Payload
        var encryption: EncryptionAlgorithm
        var compression: CompressionAlgorithm
    }

    nonisolated static func decodeDetailed(
        from image: UIImage,
        password: String
    ) async throws -> Decoded {
        try await Task.detached(priority: .userInitiated) {
            try syncDecode(image: image, password: password)
        }.value
    }

    /// Tries every contact's keys. Pictures from a contact and those made for
    /// one both open, and the result says which it was.
    struct ContactDecoded: Sendable {
        var decoded: Decoded
        var contact: Contact
        var isOwn: Bool
    }

    nonisolated static func decode(from image: UIImage, contacts: [Contact]) async throws -> ContactDecoded {
        try await Task.detached(priority: .userInitiated) {
            try syncDecode(image: image, contacts: contacts)
        }.value
    }

    nonisolated static func probe(_ image: UIImage) async -> ProbeResult {
        await Task.detached(priority: .userInitiated) {
            syncProbe(image: image)
        }.value
    }

    struct ProbeResult: Sendable {
        var hasHiddenData: Bool
        var encryption: EncryptionAlgorithm?
        var compression: CompressionAlgorithm?
        /// Identifies "this image" for the decode back-off: the header's salt,
        /// or the bytes a v4 salt would occupy when no header is readable.
        var salt: Data?
        /// The marker was read in the image itself. Such images know only passwords.
        var hasMarker = false
        var requiresPassword: Bool { encryption?.requiresPassword ?? false }
    }

    // MARK: - Encode

    nonisolated private static func syncEncode(
        payload: Payload,
        image: UIImage,
        options: StegoOptions
    ) throws -> UIImage {
        guard payload.rawByteCount > 0 else { throw StegoError.emptyMessage }
        if options.encryption.requiresPassword && options.contactKey == nil && options.password.isEmpty {
            throw StegoError.passwordRequired
        }

        // Downscale huge inputs per user policy. LSB-embedded photos compress
        // poorly as PNG, so a 12 MP camera shot at original resolution can
        // produce a 30–50 MB export. Default 2048 long-edge keeps it ~3–5 MB.
        let prepared = options.maxImageEdge.map {
            image.downscaledForStego(maxEdge: $0)
        } ?? image.downscaledForStego(maxEdge: Int.max)
        guard let raw = prepared.pixelData() else {
            throw StegoError.imageConversionFailed
        }

        var pixels = raw.data
        flattenToOpaque(&pixels)
        let pixelCount = raw.width * raw.height
        let rgbCount = pixelCount * 3
        guard rgbCount > PayloadHeader.bitSize else {
            throw StegoError.messageTooLarge
        }

        // 1) wrap in envelope (v3) and compress
        let messageData = PayloadEnvelope.encode(payload)
        // The decoder refuses to inflate past this limit, so never produce a
        // payload the recipient would be unable to open.
        guard messageData.count <= CompressionService.maxDecompressedSize else {
            throw StegoError.messageTooLarge
        }
        let compressed = try CompressionService.compress(messageData, using: options.compression)

        // 2) embed: hidden format with a password, marked format without one
        if options.encryption.requiresPassword {
            try StealthFormat.embed(
                compressed,
                encryption: options.encryption,
                compression: options.compression,
                secret: options.secret,
                into: &pixels,
                rgbCount: rgbCount
            )
        } else {
            try embedMarked(
                compressed,
                compression: options.compression,
                into: &pixels,
                rgbCount: rgbCount
            )
        }

        // Use scale 1 — the prepared image was rendered at 1x, and we want the
        // resulting UIImage's point-size to match its pixel-size so export
        // doesn't accidentally up- or down-sample on save.
        guard let out = UIImage.from(
            pixelData: pixels,
            width: raw.width,
            height: raw.height,
            scale: 1
        ) else {
            throw StegoError.imageConversionFailed
        }
        try verifyExportRoundTrip(of: out, expected: pixels)
        return out
    }

    /// Format v3 for payloads without a password. Nothing protects these and
    /// anyone may read them, so the header stays readable: it is how the
    /// recipient's app finds the data without being given anything.
    nonisolated private static func embedMarked(
        _ body: Data,
        compression: CompressionAlgorithm,
        into pixels: inout [UInt8],
        rgbCount: Int
    ) throws {
        // Keep some slack so rejection sampling stays fast.
        guard body.count * 8 <= (rgbCount - PayloadHeader.bitSize) * 9 / 10 else {
            throw StegoError.messageTooLarge
        }

        let salt = CryptoService.randomBytes(count: CryptoService.saltSize)
        let header = PayloadHeader(
            version: PayloadHeader.currentVersion,
            encryption: .none,
            compression: compression,
            salt: salt,
            nonce: Data(count: CryptoService.nonceSize),
            bodyLength: UInt32(body.count)
        )
        embedSequential(bits: bits(of: PayloadCodec.encode(header)), into: &pixels, startOffset: 0)

        // The recipient is never asked for a password here, so positions are
        // always keyed to the empty one.
        let seed = try CryptoService.deriveSeed(
            password: "",
            salt: salt,
            version: PayloadHeader.currentVersion
        )
        embedRandom(
            bits: bits(of: body),
            into: &pixels,
            rgbCount: rgbCount,
            reservedPrefix: PayloadHeader.bitSize,
            seed: seed
        )
    }

    /// Composites any transparency onto white and makes every pixel opaque.
    /// Colour is stored premultiplied in memory but straight in PNG, so with
    /// alpha < 255 the RGB bytes change on the way through export and the LSBs
    /// are lost — at alpha 0 the colour is not stored at all. Opaque pixels are
    /// left untouched.
    nonisolated private static func flattenToOpaque(_ pixels: inout [UInt8]) {
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = pixels[i + 3]
            guard alpha != 255 else { continue }
            let white = 255 - Int(alpha)
            pixels[i]     = UInt8(min(255, Int(pixels[i]) + white))
            pixels[i + 1] = UInt8(min(255, Int(pixels[i + 1]) + white))
            pixels[i + 2] = UInt8(min(255, Int(pixels[i + 2]) + white))
            pixels[i + 3] = 255
        }
    }

    /// Runs the embedded image through the same PNG path the export uses and
    /// compares every carrier bit, so a result the recipient couldn't read is
    /// reported here rather than discovered after it has been sent.
    nonisolated private static func verifyExportRoundTrip(
        of image: UIImage,
        expected: [UInt8]
    ) throws {
        guard
            let png = image.pngData(),
            let reloaded = UIImage(data: png)?.pixelData(),
            reloaded.data.count == expected.count
        else {
            throw StegoError.pngExportFailed
        }
        for i in stride(from: 0, to: expected.count, by: 4) {
            let difference = (reloaded.data[i] ^ expected[i])
                | (reloaded.data[i + 1] ^ expected[i + 1])
                | (reloaded.data[i + 2] ^ expected[i + 2])
            guard difference & 1 == 0 else { throw StegoError.pngExportFailed }
        }
    }

    // MARK: - Decode

    nonisolated private static func syncDecode(
        image: UIImage,
        password: String
    ) throws -> Decoded {
        guard let raw = image.pixelData() else {
            throw StegoError.imageConversionFailed
        }

        let pixels = raw.data
        let pixelCount = raw.width * raw.height
        let rgbCount = pixelCount * 3
        guard rgbCount > PayloadHeader.bitSize else {
            throw StegoError.noHiddenData
        }

        let headerBits = readSequential(
            from: pixels,
            startOffset: 0,
            bitCount: PayloadHeader.bitSize
        )
        let headerData = bytes(fromBits: headerBits)
        let header: PayloadHeader
        do {
            header = try PayloadCodec.decode(headerData)
        } catch StegoError.unsupportedVersion(let version) {
            throw StegoError.unsupportedVersion(version)
        } catch StegoError.unsupportedAlgorithm {
            throw StegoError.unsupportedAlgorithm
        } catch {
            // No readable header: either nothing is here or it's a v4 payload,
            // and only the password can tell which.
            guard !password.isEmpty else { throw error }
            return try decodeHidden(pixels: pixels, rgbCount: rgbCount, secret: .password(password))
        }

        if header.encryption.requiresPassword && password.isEmpty {
            throw StegoError.passwordRequired
        }

        let bodyByteCount = Int(header.bodyLength)
        let bodyBitCount = bodyByteCount * 8
        guard bodyBitCount <= rgbCount - PayloadHeader.bitSize else {
            throw StegoError.headerCorrupted
        }

        let payload = try decodeHeaderedBody(
            header: header,
            pixels: pixels,
            rgbCount: rgbCount,
            bodyBitCount: bodyBitCount,
            password: password
        )
        return Decoded(payload: payload, encryption: header.encryption, compression: header.compression)
    }

    nonisolated private static func decodeHidden(
        pixels: [UInt8],
        rgbCount: Int,
        secret: StegoSecret
    ) throws -> Decoded {
        let extracted = try StealthFormat.extract(from: pixels, rgbCount: rgbCount, secret: secret)
        let message = try CompressionService.decompress(extracted.plaintext, using: extracted.compression)
        return Decoded(
            payload: try PayloadEnvelope.decode(message),
            encryption: extracted.encryption,
            compression: extracted.compression
        )
    }

    nonisolated private static func syncDecode(image: UIImage, contacts: [Contact]) throws -> ContactDecoded {
        guard let raw = image.pixelData() else { throw StegoError.imageConversionFailed }
        let rgbCount = raw.width * raw.height * 3
        let keys = contacts.flatMap { [$0.receive, $0.send] }
        guard let match = StealthFormat.firstMatch(in: raw.data, rgbCount: rgbCount, contactKeys: keys) else {
            throw StegoError.wrongPasswordOrCorrupted
        }
        return ContactDecoded(
            decoded: try decodeHidden(pixels: raw.data, rgbCount: rgbCount, secret: .contact(keys[match])),
            contact: contacts[match / 2],
            isOwn: match % 2 == 1
        )
    }

    nonisolated private static func decodeHeaderedBody(
        header: PayloadHeader,
        pixels: [UInt8],
        rgbCount: Int,
        bodyBitCount: Int,
        password: String
    ) throws -> Payload {
        guard header.encryption == .none else {
            return try decodeBody(
                header: header,
                pixels: pixels,
                rgbCount: rgbCount,
                bodyBitCount: bodyBitCount,
                password: password
            )
        }

        // Unencrypted payloads are keyed to the empty password. Images exported
        // by earlier builds may be keyed to a password that was left in the
        // hidden field, so whatever is typed now is tried as a fallback.
        do {
            return try decodeBody(
                header: header,
                pixels: pixels,
                rgbCount: rgbCount,
                bodyBitCount: bodyBitCount,
                password: ""
            )
        } catch {
            guard !password.isEmpty else { throw error }
            return try decodeBody(
                header: header,
                pixels: pixels,
                rgbCount: rgbCount,
                bodyBitCount: bodyBitCount,
                password: password
            )
        }
    }

    nonisolated private static func decodeBody(
        header: PayloadHeader,
        pixels: [UInt8],
        rgbCount: Int,
        bodyBitCount: Int,
        password: String
    ) throws -> Payload {
        let seed = try CryptoService.deriveSeed(
            password: password,
            salt: header.salt,
            version: header.version
        )
        let bodyBits = readRandom(
            from: pixels,
            rgbCount: rgbCount,
            reservedPrefix: PayloadHeader.bitSize,
            bitCount: bodyBitCount,
            seed: seed
        )
        let encrypted = bytes(fromBits: bodyBits)

        let compressed: Data
        switch header.encryption {
        case .none:
            compressed = encrypted
        case .aesGCM, .chaChaPoly:
            let key = try CryptoService.deriveKey(
                password: password,
                salt: header.salt,
                info: "veilix.enc.v1",
                version: header.version
            )
            compressed = try CryptoService.decrypt(
                encrypted,
                algorithm: header.encryption,
                key: key,
                nonce: header.nonce
            )
        }

        let decompressed = try CompressionService.decompress(compressed, using: header.compression)

        switch header.version {
        case 1, 2:
            // Legacy: body bytes are raw UTF-8 text, no envelope wrapper.
            guard let text = String(data: decompressed, encoding: .utf8) else {
                throw StegoError.decodingFailed
            }
            return .text(text)
        case 3:
            return try PayloadEnvelope.decode(decompressed)
        default:
            throw StegoError.unsupportedVersion(header.version)
        }
    }

    // MARK: - Probe

    nonisolated private static func syncProbe(image: UIImage) -> ProbeResult {
        guard let raw = image.pixelData() else {
            return ProbeResult(hasHiddenData: false, encryption: nil, compression: nil)
        }
        let pixelCount = raw.width * raw.height
        let rgbCount = pixelCount * 3
        guard rgbCount > PayloadHeader.bitSize else {
            return ProbeResult(hasHiddenData: false, encryption: nil, compression: nil)
        }
        let headerBits = readSequential(
            from: raw.data,
            startOffset: 0,
            bitCount: PayloadHeader.bitSize
        )
        let headerData = bytes(fromBits: headerBits)
        guard let header = try? PayloadCodec.decode(headerData) else {
            return ProbeResult(
                hasHiddenData: false,
                encryption: nil,
                compression: nil,
                salt: StealthFormat.candidateSalt(in: raw.data, rgbCount: rgbCount)
            )
        }
        return ProbeResult(
            hasHiddenData: true,
            encryption: header.encryption,
            compression: header.compression,
            salt: header.salt,
            hasMarker: true
        )
    }

    // MARK: - LSB primitives (RGB-only, alpha skipped)

    @inline(__always)
    nonisolated static func byteIndex(forRGBOffset offset: Int) -> Int {
        let pixel = offset / 3
        let channel = offset % 3
        return pixel * 4 + channel
    }

    nonisolated private static func bits(of data: Data) -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(data.count * 8)
        for byte in data {
            for shift in stride(from: 7, through: 0, by: -1) {
                out.append((byte >> shift) & 1)
            }
        }
        return out
    }

    nonisolated private static func bytes(fromBits bits: [UInt8]) -> Data {
        var out = Data(capacity: bits.count / 8)
        var current: UInt8 = 0
        for (i, bit) in bits.enumerated() {
            current = (current << 1) | (bit & 1)
            if i % 8 == 7 {
                out.append(current)
                current = 0
            }
        }
        return out
    }

    nonisolated private static func embedSequential(
        bits: [UInt8],
        into pixels: inout [UInt8],
        startOffset: Int
    ) {
        for (i, bit) in bits.enumerated() {
            let idx = byteIndex(forRGBOffset: startOffset + i)
            pixels[idx] = (pixels[idx] & 0xFE) | (bit & 1)
        }
    }

    nonisolated private static func readSequential(
        from pixels: [UInt8],
        startOffset: Int,
        bitCount: Int
    ) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: bitCount)
        for i in 0..<bitCount {
            let idx = byteIndex(forRGBOffset: startOffset + i)
            out[i] = pixels[idx] & 1
        }
        return out
    }

    nonisolated private static func embedRandom(
        bits: [UInt8],
        into pixels: inout [UInt8],
        rgbCount: Int,
        reservedPrefix: Int,
        seed: UInt64
    ) {
        let range = rgbCount - reservedPrefix
        guard range > 0, !bits.isEmpty else { return }

        var rng = SplitMix64(seed: seed)
        var used = PositionSet(count: range)

        for bit in bits {
            var position: Int
            repeat {
                position = Int(rng.next() % UInt64(range))
            } while !used.insert(position)
            let idx = byteIndex(forRGBOffset: reservedPrefix + position)
            pixels[idx] = (pixels[idx] & 0xFE) | (bit & 1)
        }
    }

    nonisolated private static func readRandom(
        from pixels: [UInt8],
        rgbCount: Int,
        reservedPrefix: Int,
        bitCount: Int,
        seed: UInt64
    ) -> [UInt8] {
        let range = rgbCount - reservedPrefix
        var out = [UInt8](repeating: 0, count: bitCount)
        guard range > 0, bitCount > 0 else { return out }

        var rng = SplitMix64(seed: seed)
        var used = PositionSet(count: range)

        for i in 0..<bitCount {
            var position: Int
            repeat {
                position = Int(rng.next() % UInt64(range))
            } while !used.insert(position)
            let idx = byteIndex(forRGBOffset: reservedPrefix + position)
            out[i] = pixels[idx] & 1
        }
        return out
    }
}
