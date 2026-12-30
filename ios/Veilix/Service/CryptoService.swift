//
//  CryptoService.swift
//  Veilix
//

import Foundation
import CommonCrypto
import CryptoKit

nonisolated enum CryptoService {
    static let nonceSize = 12
    static let saltSize = 16
    static let keySize = 32

    /// PBKDF2 work factor of formats v2 and v3. Kept only so existing images
    /// still open; new images use `StealthFormat.kdfRounds`.
    static let pbkdf2Rounds = 200_000

    static func randomBytes(count: Int) -> Data {
        var data = Data(count: count)
        data.withUnsafeMutableBytes { ptr in
            if let base = ptr.baseAddress {
                _ = SecRandomCopyBytes(kSecRandomDefault, count, base)
            }
        }
        return data
    }

    // MARK: - Key derivation

    /// Derives an encryption key. `version` selects the KDF generation:
    ///   • v1 — legacy HKDF directly on password+salt+info (kept for decoding
    ///         images embedded with the first release).
    ///   • v2 + v3 — PBKDF2 (200k rounds) → master key, then HKDF expansion
    ///         for domain separation via `info`. v3 differs from v2 only in
    ///         the *body content* (envelope vs raw UTF-8), the key derivation
    ///         pipeline is identical.
    static func deriveKey(
        password: String,
        salt: Data,
        info: String,
        version: UInt8
    ) throws -> SymmetricKey {
        switch version {
        case 1:
            return HKDF<SHA256>.deriveKey(
                inputKeyMaterial: SymmetricKey(data: Data(password.utf8)),
                salt: salt,
                info: Data(info.utf8),
                outputByteCount: keySize
            )
        case 2, 3:
            let master = try pbkdf2Master(password: password, salt: salt)
            return HKDF<SHA256>.deriveKey(
                inputKeyMaterial: master,
                salt: Data(),
                info: Data(info.utf8),
                outputByteCount: keySize
            )
        default:
            throw StegoError.unsupportedVersion(version)
        }
    }

    static func deriveSeed(password: String, salt: Data, version: UInt8) throws -> UInt64 {
        let raw: SymmetricKey
        switch version {
        case 1:
            raw = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: SymmetricKey(data: Data(password.utf8)),
                salt: salt,
                info: Data("veilix.seed.v1".utf8),
                outputByteCount: 8
            )
        case 2, 3:
            let master = try pbkdf2Master(password: password, salt: salt)
            raw = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: master,
                salt: Data(),
                info: Data("veilix.seed.v1".utf8),
                outputByteCount: 8
            )
        default:
            throw StegoError.unsupportedVersion(version)
        }
        return raw.withUnsafeBytes { $0.load(as: UInt64.self) }
    }

    /// PBKDF2-HMAC-SHA256, hand-rolled because Apple's CryptoKit doesn't ship
    /// PBKDF2 (the `KDF.Insecure.PBKDF2` symbol lives in `_CryptoExtras` from
    /// swift-crypto, not in the framework). HMAC<SHA256> _is_ in CryptoKit, so
    /// the only piece we implement is the iteration loop. dkLen here is
    /// always 32 (SHA256 output), so a single PRF block suffices and the
    /// outer concatenation loop is skipped.
    private static func pbkdf2Master(password: String, salt: Data) throws -> SymmetricKey {
        let key = SymmetricKey(data: Data(password.utf8))
        var block = salt
        // Block index 1 (big-endian) per RFC 2898 § 5.2.
        block.append(contentsOf: [0, 0, 0, 1])

        var u = Data(HMAC<SHA256>.authenticationCode(for: block, using: key))
        var result = u

        for _ in 1..<pbkdf2Rounds {
            u = Data(HMAC<SHA256>.authenticationCode(for: u, using: key))
            for i in 0..<result.count { result[i] ^= u[i] }
        }
        return SymmetricKey(data: result)
    }

    /// PBKDF2-HMAC-SHA256 from the system, for everything newer than v3.
    static func pbkdf2(password: Data, salt: Data, rounds: UInt32, count: Int) throws -> Data {
        var output = [UInt8](repeating: 0, count: count)
        let status = password.withUnsafeBytes { passwordPointer in
            salt.withUnsafeBytes { saltPointer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordPointer.bindMemory(to: CChar.self).baseAddress,
                    password.count,
                    saltPointer.bindMemory(to: UInt8.self).baseAddress,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    rounds,
                    &output,
                    output.count
                )
            }
        }
        guard status == kCCSuccess else { throw StegoError.encryptionFailed }
        return Data(output)
    }

    // MARK: - Encryption

    static func encrypt(
        _ data: Data,
        algorithm: EncryptionAlgorithm,
        key: SymmetricKey,
        nonce: Data,
        authenticating associatedData: Data = Data()
    ) throws -> Data {
        switch algorithm {
        case .none:
            return data
        case .aesGCM:
            do {
                let gcmNonce = try AES.GCM.Nonce(data: nonce)
                let sealed = try AES.GCM.seal(
                    data,
                    using: key,
                    nonce: gcmNonce,
                    authenticating: associatedData
                )
                return sealed.ciphertext + sealed.tag
            } catch {
                throw StegoError.encryptionFailed
            }
        case .chaChaPoly:
            do {
                let chaNonce = try ChaChaPoly.Nonce(data: nonce)
                let sealed = try ChaChaPoly.seal(
                    data,
                    using: key,
                    nonce: chaNonce,
                    authenticating: associatedData
                )
                return sealed.ciphertext + sealed.tag
            } catch {
                throw StegoError.encryptionFailed
            }
        }
    }

    static func decrypt(
        _ data: Data,
        algorithm: EncryptionAlgorithm,
        key: SymmetricKey,
        nonce: Data,
        authenticating associatedData: Data = Data()
    ) throws -> Data {
        switch algorithm {
        case .none:
            return data
        case .aesGCM:
            guard data.count >= 16 else { throw StegoError.wrongPasswordOrCorrupted }
            let tagStart = data.count - 16
            let ciphertext = data.prefix(tagStart)
            let tag = data.suffix(16)
            do {
                let gcmNonce = try AES.GCM.Nonce(data: nonce)
                let sealed = try AES.GCM.SealedBox(nonce: gcmNonce, ciphertext: ciphertext, tag: tag)
                return try AES.GCM.open(sealed, using: key, authenticating: associatedData)
            } catch {
                throw StegoError.wrongPasswordOrCorrupted
            }
        case .chaChaPoly:
            guard data.count >= 16 else { throw StegoError.wrongPasswordOrCorrupted }
            let tagStart = data.count - 16
            let ciphertext = data.prefix(tagStart)
            let tag = data.suffix(16)
            do {
                let chaNonce = try ChaChaPoly.Nonce(data: nonce)
                let sealed = try ChaChaPoly.SealedBox(nonce: chaNonce, ciphertext: ciphertext, tag: tag)
                return try ChaChaPoly.open(sealed, using: key, authenticating: associatedData)
            } catch {
                throw StegoError.wrongPasswordOrCorrupted
            }
        }
    }
}
