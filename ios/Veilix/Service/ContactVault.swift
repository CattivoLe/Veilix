//
//  ContactVault.swift
//  Veilix
//
//  What is written to the keychain: the contacts as they are, or sealed once
//  more under the contacts password. That second layer sits inside the
//  keychain's own protection, so a face or passcode alone doesn't open it.
//

import CryptoKit
import Foundation

nonisolated enum ContactVault {
    private struct Version: Codable { var v: Int }

    private struct Locked: Codable {
        struct Lock: Codable {
            var salt: Data
            var box: Data
        }
        var v = ContactBook.currentVersion
        var lock: Lock
    }

    /// The key made from the contacts password, kept while contacts are open
    /// so that saving doesn't ask for the password again.
    struct LockKey: Equatable, Sendable {
        var salt: Data
        var key: Data

        init(password: String, salt: Data = CryptoService.randomBytes(count: CryptoService.saltSize)) throws {
            self.salt = salt
            key = try CryptoService.pbkdf2(
                password: Data(password.precomposedStringWithCanonicalMapping.utf8),
                salt: salt,
                rounds: StealthFormat.kdfRounds,
                count: CryptoService.keySize
            )
        }
    }

    enum Opened: Equatable {
        case book(ContactBook)
        case locked(salt: Data, box: Data)
    }

    private static let label = Data("veilix.contacts.v1".utf8)

    static func open(_ data: Data) throws -> Opened {
        let decoder = JSONDecoder()
        guard let version = try? decoder.decode(Version.self, from: data) else { throw ContactBook.Failure.damaged }
        guard version.v == ContactBook.currentVersion else { throw ContactBook.Failure.newerVersion }
        if let locked = try? decoder.decode(Locked.self, from: data) {
            return .locked(salt: locked.lock.salt, box: locked.lock.box)
        }
        guard let book = try? decoder.decode(ContactBook.self, from: data) else { throw ContactBook.Failure.damaged }
        return .book(book)
    }

    /// Nil if the key is wrong.
    static func unlock(box: Data, with key: LockKey) throws -> ContactBook? {
        guard
            let sealed = try? AES.GCM.SealedBox(combined: box),
            let plain = try? AES.GCM.open(sealed, using: SymmetricKey(data: key.key), authenticating: label)
        else { return nil }
        guard case .book(let book) = try open(plain) else { throw ContactBook.Failure.damaged }
        return book
    }

    static func seal(_ book: ContactBook, with key: LockKey?) throws -> Data {
        let encoder = JSONEncoder()
        let plain = try encoder.encode(book)
        guard let key else { return plain }
        let box = try AES.GCM.seal(plain, using: SymmetricKey(data: key.key), authenticating: label)
        guard let combined = box.combined else { throw StegoError.encryptionFailed }
        return try encoder.encode(Locked(lock: .init(salt: key.salt, box: combined)))
    }
}
