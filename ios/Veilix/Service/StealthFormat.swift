//
//  StealthFormat.swift
//  Veilix
//
//  Format v4, used for everything protected by a password or a contact's key.
//  Nothing in the image announces that a payload is there: no magic bytes, no readable header, and
//  without the password the embedded bits can't be told apart from noise by
//  reading them. Full specification: docs/FORMAT.md.
//
//    salt (16 B)        fixed public pseudo-random positions
//    sealed meta (23 B) password-derived positions, AES-256-GCM
//    body               password-derived positions, chosen AEAD
//
//  Bits are written with LSB matching (±1) rather than LSB replacement, which
//  leaves the pair-of-values histogram artefact that classic detectors look for.
//

import Foundation
import CryptoKit

nonisolated enum StealthFormat {
    static let version: UInt8 = 4
    static let saltSize = 16
    static let metaSize = 7
    static let tagSize = 16
    static let sealedMetaSize = metaSize + tagSize
    static let kdfRounds: UInt32 = 600_000

    /// Public: the salt has to be readable before any key exists.
    private static let saltPositionSeed: UInt64 = 0x5645_494C_4958_5634 // "VEILIXV4"
    private static let saltBitCount = saltSize * 8
    private static let sealedMetaBitCount = sealedMetaSize * 8
    /// Each key derived from the random salt seals exactly one message.
    private static let fixedNonce = Data(count: CryptoService.nonceSize)

    /// Same 90% slack as the marked format, keeps rejection sampling fast.
    private static func fits(bodySize: Int, rgbCount: Int) -> Bool {
        let usable = rgbCount - saltBitCount
        return usable > 0 && (sealedMetaSize + bodySize) * 8 <= usable * 9 / 10
    }

    // MARK: - Embed

    static func embed(
        _ plaintext: Data,
        encryption: EncryptionAlgorithm,
        compression: CompressionAlgorithm,
        secret: StegoSecret,
        into pixels: inout [UInt8],
        rgbCount: Int
    ) throws {
        // Checked first: no reason to spend the key derivation on a payload
        // that doesn't fit.
        guard fits(bodySize: plaintext.count + tagSize, rgbCount: rgbCount) else {
            throw StegoError.messageTooLarge
        }

        let salt = CryptoService.randomBytes(count: saltSize)
        let keys = try deriveKeys(secret: secret, salt: salt)

        var meta = Data([version, encryption.rawValue, compression.rawValue])
        let bodySize = UInt32(plaintext.count + tagSize)
        meta.append(contentsOf: withUnsafeBytes(of: bodySize.bigEndian, Array.init))

        let sealedMeta = try CryptoService.encrypt(
            meta,
            algorithm: .aesGCM,
            key: keys.meta,
            nonce: fixedNonce,
            authenticating: salt
        )
        let body = try CryptoService.encrypt(
            plaintext,
            algorithm: encryption,
            key: keys.body,
            nonce: fixedNonce,
            authenticating: salt + meta
        )

        var taken = PositionSet(count: rgbCount)
        var writer = MatchingWriter()

        var saltPositions = SplitMix64(seed: saltPositionSeed)
        for bit in BitSequence(salt) {
            let offset = nextFreeOffset(in: &taken, range: rgbCount) { saltPositions.next() }
            writer.write(bit, at: offset, in: &pixels)
        }

        var positions = KeystreamRNG(key: keys.positions)
        for bit in BitSequence(sealedMeta + body) {
            let offset = try nextFreeOffset(in: &taken, range: rgbCount) { try positions.next() }
            writer.write(bit, at: offset, in: &pixels)
        }
    }

    // MARK: - Extract

    struct Extracted {
        var encryption: EncryptionAlgorithm
        var compression: CompressionAlgorithm
        var plaintext: Data
    }

    /// A wrong password and an image with nothing in it look exactly the same
    /// here — both end in `wrongPasswordOrCorrupted`. That's the point.
    static func extract(
        from pixels: [UInt8],
        rgbCount: Int,
        secret: StegoSecret
    ) throws -> Extracted {
        guard fits(bodySize: 0, rgbCount: rgbCount) else {
            throw StegoError.wrongPasswordOrCorrupted
        }

        var taken = PositionSet(count: rgbCount)
        var saltPositions = SplitMix64(seed: saltPositionSeed)
        let salt = try read(saltSize, from: pixels, taken: &taken, range: rgbCount) {
            saltPositions.next()
        }

        let keys = try deriveKeys(secret: secret, salt: salt)
        var positions = KeystreamRNG(key: keys.positions)

        let sealedMeta = try read(sealedMetaSize, from: pixels, taken: &taken, range: rgbCount) {
            try positions.next()
        }
        let meta = try CryptoService.decrypt(
            sealedMeta,
            algorithm: .aesGCM,
            key: keys.meta,
            nonce: fixedNonce,
            authenticating: salt
        )
        let fields = Array(meta)
        guard fields.count == metaSize else { throw StegoError.wrongPasswordOrCorrupted }
        guard fields[0] == version else { throw StegoError.unsupportedVersion(fields[0]) }
        guard
            let encryption = EncryptionAlgorithm(rawValue: fields[1]),
            encryption.requiresPassword,
            let compression = CompressionAlgorithm(rawValue: fields[2])
        else {
            throw StegoError.unsupportedAlgorithm
        }

        let bodySize = fields[3...6].reduce(0) { ($0 << 8) | Int($1) }
        guard fits(bodySize: bodySize, rgbCount: rgbCount) else {
            throw StegoError.wrongPasswordOrCorrupted
        }

        let body = try read(bodySize, from: pixels, taken: &taken, range: rgbCount) {
            try positions.next()
        }
        let plaintext = try CryptoService.decrypt(
            body,
            algorithm: encryption,
            key: keys.body,
            nonce: fixedNonce,
            authenticating: salt + meta
        )
        return Extracted(encryption: encryption, compression: compression, plaintext: plaintext)
    }

    /// Finds which of several contact keys opens the image. Only the sealed
    /// meta is read for each, and in small sets: the full bookkeeping of taken
    /// positions costs megabytes, and there may be hundreds of keys.
    static func firstMatch(in pixels: [UInt8], rgbCount: Int, contactKeys: [Data]) -> Int? {
        guard !contactKeys.isEmpty, fits(bodySize: 0, rgbCount: rgbCount) else { return nil }
        var saltTaken = SmallPositionSet()
        var saltPositions = SplitMix64(seed: saltPositionSeed)
        let salt = read(saltSize, from: pixels, taken: &saltTaken, range: rgbCount) { saltPositions.next() }

        return contactKeys.firstIndex { key in
            guard let keys = try? deriveKeys(secret: .contact(key), salt: salt) else { return false }
            var taken = saltTaken
            var positions = KeystreamRNG(key: keys.positions, firstRead: 4096)
            let sealed = try? read(sealedMetaSize, from: pixels, taken: &taken, range: rgbCount) {
                try positions.next()
            }
            guard let sealed else { return false }
            return (try? CryptoService.decrypt(
                sealed, algorithm: .aesGCM, key: keys.meta, nonce: fixedNonce, authenticating: salt
            )) != nil
        }
    }

    /// The bytes that would be the salt if the image holds a v4 payload. Any
    /// image has them, so this says nothing about whether one is there. Used
    /// only to tell images apart.
    static func candidateSalt(in pixels: [UInt8], rgbCount: Int) -> Data? {
        guard rgbCount > saltBitCount else { return nil }
        var taken = PositionSet(count: rgbCount)
        var saltPositions = SplitMix64(seed: saltPositionSeed)
        return try? read(saltSize, from: pixels, taken: &taken, range: rgbCount) {
            saltPositions.next()
        }
    }

    // MARK: - Keys

    struct Keys {
        var meta: SymmetricKey
        var body: SymmetricKey
        var positions: SymmetricKey
    }

    static func deriveKeys(password: String, salt: Data) throws -> Keys {
        try deriveKeys(secret: .password(password), salt: salt)
    }

    static func deriveKeys(secret: StegoSecret, salt: Data) throws -> Keys {
        let master: SymmetricKey
        switch secret {
        case .password(let password):
            // The same password can arrive as different bytes depending on the
            // keyboard and platform ("й" as one code point or two).
            master = SymmetricKey(data: try CryptoService.pbkdf2(
                password: Data(password.precomposedStringWithCanonicalMapping.utf8),
                salt: salt,
                rounds: kdfRounds,
                count: CryptoService.keySize
            ))
        case .contact(let key):
            // Already random, so there is nothing to slow down.
            master = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: SymmetricKey(data: key),
                salt: salt,
                info: Data("veilix.v4.contact".utf8),
                outputByteCount: CryptoService.keySize
            )
        }
        func expand(_ label: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(
                inputKeyMaterial: master,
                salt: Data(),
                info: Data(label.utf8),
                outputByteCount: CryptoService.keySize
            )
        }
        return Keys(
            meta: expand("veilix.v4.meta"),
            body: expand("veilix.v4.body"),
            positions: expand("veilix.v4.positions")
        )
    }

    // MARK: - Bit plumbing

    @inline(__always)
    private static func nextFreeOffset<Taken: TakenPositions>(
        in taken: inout Taken,
        range: Int,
        using next: () throws -> UInt64
    ) rethrows -> Int {
        var offset: Int
        repeat {
            offset = Int(try next() % UInt64(range))
        } while !taken.insert(offset)
        return offset
    }

    private static func read<Taken: TakenPositions>(
        _ byteCount: Int,
        from pixels: [UInt8],
        taken: inout Taken,
        range: Int,
        using next: () throws -> UInt64
    ) rethrows -> Data {
        var out = [UInt8](repeating: 0, count: byteCount)
        for i in 0..<byteCount {
            var byte: UInt8 = 0
            for _ in 0..<8 {
                let offset = try nextFreeOffset(in: &taken, range: range, using: next)
                let index = SteganographyService.byteIndex(forRGBOffset: offset)
                byte = (byte << 1) | (pixels[index] & 1)
            }
            out[i] = byte
        }
        return Data(out)
    }

    /// Most significant bit of each byte first.
    private struct BitSequence: Sequence, IteratorProtocol {
        private let bytes: [UInt8]
        private var index = 0
        private var shift = 7

        init(_ data: Data) { bytes = Array(data) }

        mutating func next() -> UInt8? {
            guard index < bytes.count else { return nil }
            let bit = (bytes[index] >> UInt8(shift)) & 1
            shift -= 1
            if shift < 0 {
                shift = 7
                index += 1
            }
            return bit
        }
    }

    /// LSB matching: a channel whose LSB is already right is left alone, any
    /// other one moves by ±1 in a random direction. Only the LSB carries data,
    /// so the direction needs no agreement with the reader.
    private struct MatchingWriter {
        private var generator = SystemRandomNumberGenerator()
        private var directionBits: UInt64 = 0
        private var directionsLeft = 0

        mutating func write(_ bit: UInt8, at offset: Int, in pixels: inout [UInt8]) {
            let index = SteganographyService.byteIndex(forRGBOffset: offset)
            let value = pixels[index]
            guard value & 1 != bit else { return }

            let moveUp: Bool
            if value == 0 {
                moveUp = true
            } else if value == 255 {
                moveUp = false
            } else {
                if directionsLeft == 0 {
                    directionBits = generator.next()
                    directionsLeft = 64
                }
                moveUp = directionBits & 1 == 1
                directionBits >>= 1
                directionsLeft -= 1
            }
            pixels[index] = moveUp ? value + 1 : value - 1
        }
    }
}

/// Remembers which positions are in use; `insert` is false for a taken one.
nonisolated protocol TakenPositions {
    mutating func insert(_ position: Int) -> Bool
}

nonisolated extension PositionSet: TakenPositions { }

/// For a few hundred positions out of millions.
nonisolated struct SmallPositionSet: TakenPositions {
    private var taken: Set<Int> = []

    mutating func insert(_ position: Int) -> Bool { taken.insert(position).inserted }
}

/// Cryptographic source of carrier positions: AES-CTR keystream, produced by
/// sealing zeros with AES-GCM from CryptoKit, read as big-endian 64-bit values.
nonisolated struct KeystreamRNG {
    private static let chunkSize = 1 << 20

    private let key: SymmetricKey
    private var chunkIndex: UInt64 = 0
    private var buffer: [UInt8] = []
    private var position = 0

    /// `firstRead` limits how much of the first chunk is prepared up front, for
    /// a caller that needs only the beginning.
    private let firstRead: Int

    init(key: SymmetricKey, firstRead: Int = KeystreamRNG.chunkSize) {
        self.key = key
        self.firstRead = min(firstRead, Self.chunkSize)
    }

    mutating func next() throws -> UInt64 {
        if position + 8 > buffer.count {
            try refill()
        }
        var value: UInt64 = 0
        for i in 0..<8 {
            value = (value << 8) | UInt64(buffer[position + i])
        }
        position += 8
        return value
    }

    private mutating func refill() throws {
        if chunkIndex == 0 {
            // The start of the same keystream, so growing it keeps the place.
            buffer = try chunk(0, size: buffer.isEmpty ? firstRead : Self.chunkSize)
            if buffer.count == Self.chunkSize { chunkIndex = 1 }
            return
        }
        buffer = try chunk(chunkIndex, size: Self.chunkSize)
        position = 0
        chunkIndex += 1
    }

    private func chunk(_ index: UInt64, size: Int) throws -> [UInt8] {
        var nonce = Data(count: 4)
        nonce.append(contentsOf: withUnsafeBytes(of: index.bigEndian, Array.init))
        let sealed = try AES.GCM.seal(Data(count: size), using: key, nonce: AES.GCM.Nonce(data: nonce))
        return Array(sealed.ciphertext)
    }
}
