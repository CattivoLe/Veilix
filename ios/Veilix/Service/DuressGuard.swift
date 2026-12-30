//
//  DuressGuard.swift
//  Veilix
//
//  The wipe password: typed in place of a real one, it erases all contacts and
//  everything open, and the person watching sees an ordinary answer.
//
//  Whether one is set must not show. So the stored check always exists, filled
//  with random bytes until a password is chosen, and checking always costs the
//  same. For the same reason nothing here is logged.
//

import Foundation

nonisolated struct DuressGuard: Sendable {
    private static let saltSize = CryptoService.saltSize
    private static let hashSize = CryptoService.keySize

    let storage: any SecretStorage

    init(storage: any SecretStorage = KeychainStorage()) {
        self.storage = storage
    }

    /// Changes with every new wipe password and every wipe. The app compares it
    /// after a pause to notice a wipe made in the share extension.
    var fingerprint: Data? { try? storage.read(.wipeCheck, context: nil) }

    /// At launch: finishes a wipe that was cut short, and makes sure there is
    /// a check to compare with.
    func prepare() {
        do {
            if try storage.read(.wipeMarker, context: nil) != nil {
                wipe()
            } else if try storage.read(.wipeCheck, context: nil) == nil {
                clearPassword()
            }
        } catch {
            // Unreadable isn't the same as absent: overwriting would drop a
            // password that is set.
        }
    }

    func matches(_ password: String) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let stored = fingerprint.flatMap { $0.count == Self.saltSize + Self.hashSize ? $0 : nil }
            let record = stored ?? Self.randomRecord()
            guard let hash = try? Self.hash(password, salt: record.prefix(Self.saltSize)) else { return false }
            let difference = zip(hash, record.suffix(Self.hashSize)).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) }
            return difference == 0 && stored != nil
        }.value
    }

    func setPassword(_ password: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            let salt = CryptoService.randomBytes(count: Self.saltSize)
            try storage.write(salt + Self.hash(password, salt: salt), to: .wipeCheck, context: nil)
        }.value
    }

    func clearPassword() {
        try? storage.write(Self.randomRecord(), to: .wipeCheck, context: nil)
    }

    /// The keys go first: without them the rest is useless, even if the app is
    /// killed halfway. The marker makes the next launch finish the job.
    /// Returns whether everything is gone.
    @discardableResult
    func wipe() -> Bool {
        try? storage.write(Data([1]), to: .wipeMarker, context: nil)
        do {
            try storage.delete(.contacts)
        } catch {
            // The marker stays, and the next launch tries again.
            return false
        }
        TempExportStore.removeAll()
        do {
            try storage.write(Self.randomRecord(), to: .wipeCheck, context: nil)
            try storage.delete(.wipeMarker)
            return true
        } catch {
            // The marker stays, and the next launch tries again.
            return false
        }
    }

    private static func randomRecord() -> Data {
        CryptoService.randomBytes(count: saltSize + hashSize)
    }

    private static func hash(_ password: String, salt: Data) throws -> Data {
        try CryptoService.pbkdf2(
            password: Data(password.precomposedStringWithCanonicalMapping.utf8),
            salt: Data(salt),
            rounds: StealthFormat.kdfRounds,
            count: hashSize
        )
    }
}
