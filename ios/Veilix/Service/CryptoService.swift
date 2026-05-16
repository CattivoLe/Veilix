//
//  CryptoService.swift
//  Veilix
//

import Foundation
import CryptoKit

nonisolated enum CryptoService {
    static let nonceSize = 12
    static let saltSize = 16
    static let keySize = 32

    static func randomBytes(count: Int) -> Data {
        var data = Data(count: count)
        data.withUnsafeMutableBytes { ptr in
            if let base = ptr.baseAddress {
                _ = SecRandomCopyBytes(kSecRandomDefault, count, base)
            }
        }
        return data
    }

    static func deriveKey(password: String, salt: Data, info: String) -> SymmetricKey {
        let ikm = SymmetricKey(data: Data(password.utf8))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: salt,
            info: Data(info.utf8),
            outputByteCount: keySize
        )
    }

    static func deriveSeed(password: String, salt: Data) -> UInt64 {
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: Data(password.utf8)),
            salt: salt,
            info: Data("veilix.seed.v1".utf8),
            outputByteCount: 8
        )
        return key.withUnsafeBytes { raw in
            raw.load(as: UInt64.self)
        }
    }

    static func encrypt(
        _ data: Data,
        algorithm: EncryptionAlgorithm,
        key: SymmetricKey,
        nonce: Data
    ) throws -> Data {
        switch algorithm {
        case .none:
            return data
        case .aesGCM:
            do {
                let gcmNonce = try AES.GCM.Nonce(data: nonce)
                let sealed = try AES.GCM.seal(data, using: key, nonce: gcmNonce)
                return sealed.ciphertext + sealed.tag
            } catch {
                throw StegoError.encryptionFailed
            }
        case .chaChaPoly:
            do {
                let chaNonce = try ChaChaPoly.Nonce(data: nonce)
                let sealed = try ChaChaPoly.seal(data, using: key, nonce: chaNonce)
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
        nonce: Data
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
                return try AES.GCM.open(sealed, using: key)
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
                return try ChaChaPoly.open(sealed, using: key)
            } catch {
                throw StegoError.wrongPasswordOrCorrupted
            }
        }
    }
}
