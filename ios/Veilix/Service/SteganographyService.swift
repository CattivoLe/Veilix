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
        try await Task.detached(priority: .userInitiated) {
            try syncDecode(image: image, password: password)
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
        var requiresPassword: Bool { encryption?.requiresPassword ?? false }
    }

    // MARK: - Encode

    nonisolated private static func syncEncode(
        payload: Payload,
        image: UIImage,
        options: StegoOptions
    ) throws -> UIImage {
        guard payload.rawByteCount > 0 else { throw StegoError.emptyMessage }
        if options.encryption.requiresPassword && options.password.isEmpty {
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
        let pixelCount = raw.width * raw.height
        let rgbCount = pixelCount * 3
        guard rgbCount > PayloadHeader.bitSize else {
            throw StegoError.messageTooLarge
        }

        // 1) wrap in envelope (v3) and compress
        let messageData = PayloadEnvelope.encode(payload)
        let compressed = try CompressionService.compress(messageData, using: options.compression)

        // 2) encrypt
        let salt = CryptoService.randomBytes(count: CryptoService.saltSize)
        let nonce: Data
        let encrypted: Data
        switch options.encryption {
        case .none:
            nonce = Data(count: CryptoService.nonceSize)
            encrypted = compressed
        case .aesGCM, .chaChaPoly:
            nonce = CryptoService.randomBytes(count: CryptoService.nonceSize)
            let key = try CryptoService.deriveKey(
                password: options.password,
                salt: salt,
                info: "veilix.enc.v1",
                version: PayloadHeader.currentVersion
            )
            encrypted = try CryptoService.encrypt(
                compressed,
                algorithm: options.encryption,
                key: key,
                nonce: nonce
            )
        }

        // 3) capacity check
        let bodyBitCount = encrypted.count * 8
        let bodyCapacity = rgbCount - PayloadHeader.bitSize
        if bodyBitCount > bodyCapacity * 9 / 10 {
            // keep some slack so rejection sampling stays fast
            throw StegoError.messageTooLarge
        }

        // 4) build & embed header (deterministic, sequential)
        let header = PayloadHeader(
            version: PayloadHeader.currentVersion,
            encryption: options.encryption,
            compression: options.compression,
            salt: salt,
            nonce: nonce,
            bodyLength: UInt32(encrypted.count)
        )
        let headerData = PayloadCodec.encode(header)
        embedSequential(bits: bits(of: headerData), into: &pixels, startOffset: 0)

        // 5) embed body at pseudo-random positions
        let seed = try CryptoService.deriveSeed(
            password: options.password,
            salt: salt,
            version: PayloadHeader.currentVersion
        )
        let bodyBits = bits(of: encrypted)
        embedRandom(
            bits: bodyBits,
            into: &pixels,
            rgbCount: rgbCount,
            reservedPrefix: PayloadHeader.bitSize,
            seed: seed
        )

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
        return out
    }

    // MARK: - Decode

    nonisolated private static func syncDecode(
        image: UIImage,
        password: String
    ) throws -> Payload {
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
        let header = try PayloadCodec.decode(headerData)

        if header.encryption.requiresPassword && password.isEmpty {
            throw StegoError.passwordRequired
        }

        let bodyByteCount = Int(header.bodyLength)
        let bodyBitCount = bodyByteCount * 8
        guard bodyBitCount <= rgbCount - PayloadHeader.bitSize else {
            throw StegoError.headerCorrupted
        }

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
            return ProbeResult(hasHiddenData: false, encryption: nil, compression: nil)
        }
        return ProbeResult(
            hasHiddenData: true,
            encryption: header.encryption,
            compression: header.compression
        )
    }

    // MARK: - LSB primitives (RGB-only, alpha skipped)

    @inline(__always)
    nonisolated private static func byteIndex(forRGBOffset offset: Int) -> Int {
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
        var used = Set<Int>()
        used.reserveCapacity(bits.count)

        for bit in bits {
            var offset: Int
            repeat {
                offset = reservedPrefix + Int(rng.next() % UInt64(range))
            } while !used.insert(offset).inserted
            let idx = byteIndex(forRGBOffset: offset)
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
        var used = Set<Int>()
        used.reserveCapacity(bitCount)

        for i in 0..<bitCount {
            var offset: Int
            repeat {
                offset = reservedPrefix + Int(rng.next() % UInt64(range))
            } while !used.insert(offset).inserted
            let idx = byteIndex(forRGBOffset: offset)
            out[i] = pixels[idx] & 1
        }
        return out
    }
}
