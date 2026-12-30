//
//  ContactStore.swift
//  Veilix
//
//  Opens and saves contacts. They are readable only after the system has
//  checked the person, and after the contacts password if there is one. Nothing
//  stays in memory once the app leaves the screen.
//

import Combine
import Foundation
import LocalAuthentication

final class ContactStore: ObservableObject {
    static let shared = ContactStore()

    enum Phase: Equatable {
        case locked
        /// The device has no passcode, so there is nothing to protect them with.
        case unavailable
        case needsPassword
        case open(ContactBook)
        case newerVersion
    }

    enum PasswordResult: Equatable {
        case opened
        case wrong
        case tooEarly(until: Date)
        /// Everything was erased. Must look like an ordinary answer.
        case erased
    }

    @Published private(set) var phase: Phase = .locked
    /// The system panel is on screen; the app is inactive because of it.
    private(set) var isAuthenticating = false

    let duress: DuressGuard
    private let storage: any SecretStorage
    private let backoff: DecodeBackoffStore
    private let authenticate: @MainActor (LAContext) async -> Bool?

    private var context: LAContext?
    private var lockKey: ContactVault.LockKey?
    private var sealed: (salt: Data, box: Data)?
    /// The wipe check as it was when contacts were read.
    private var wipeFingerprint: Data?

    init(
        storage: any SecretStorage = KeychainStorage(),
        backoff: DecodeBackoffStore? = nil,
        authenticate: @escaping @MainActor (LAContext) async -> Bool? = { await ContactStore.askSystem($0) }
    ) {
        self.storage = storage
        duress = DuressGuard(storage: storage)
        self.backoff = backoff ?? DecodeBackoffStore(fileName: "contacts-backoff.json")
        self.authenticate = authenticate
    }

    // An isolated deinit crashes on some systems when the last reference goes
    // away outside a task ("pointer being freed was not allocated").
    nonisolated deinit { }

    var book: ContactBook? {
        if case .open(let book) = phase { return book }
        return nil
    }

    var hasPassword: Bool { lockKey != nil }

    /// Nil if the device can't check anyone.
    static func askSystem(_ context: LAContext) async -> Bool? {
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return nil }
        return (try? await context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: String(localized: L10n.Contacts.authReason)
        )) ?? false
    }

    // MARK: - Opening

    /// Asks the system even when nothing is saved: skipping it would tell an
    /// empty list from a full one.
    func unlock() async {
        closeIfErasedElsewhere()
        switch phase {
        case .open, .needsPassword: return
        case .locked, .unavailable, .newerVersion: break
        }
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }

        let context = LAContext()
        switch await authenticate(context) {
        case nil: phase = .unavailable
        case false?: phase = .locked
        case true?: load(with: context)
        }
    }

    private func load(with context: LAContext) {
        do {
            wipeFingerprint = duress.fingerprint
            let data = try storage.read(.contacts, context: context)
            self.context = context
            guard let data else {
                phase = .open(ContactBook())
                return
            }
            switch try ContactVault.open(data) {
            case .book(let book):
                phase = .open(book)
            case .locked(let salt, let box):
                sealed = (salt, box)
                phase = .needsPassword
            }
        } catch ContactBook.Failure.newerVersion {
            phase = .newerVersion
        } catch {
            phase = .locked
        }
    }

    /// The wipe password is checked first and even while wrong attempts are
    /// being slowed down.
    func submit(password: String) async -> PasswordResult {
        guard let sealed else { return .wrong }
        let isWipe = await duress.matches(password)
        if isWipe { eraseEverything() }
        backoff.state.forgetExpired()
        if !isWipe, let until = backoff.state.lockedUntil, until > Date() { return .tooEarly(until: until) }

        let opened = await Task.detached(priority: .userInitiated) { () -> (ContactVault.LockKey, ContactBook)? in
            guard
                let key = try? ContactVault.LockKey(password: password, salt: sealed.salt),
                let book = try? ContactVault.unlock(box: sealed.box, with: key)
            else { return nil }
            return (key, book)
        }.value
        // Only now, or the empty list would come sooner than a full one does.
        if isWipe {
            if phase == .needsPassword { phase = .open(ContactBook()) }
            return .erased
        }
        // The app may have left the screen meanwhile.
        guard case .needsPassword = phase else { return .wrong }
        guard let (key, book) = opened else {
            backoff.state.recordFailure(imageID: "")
            return .wrong
        }
        backoff.state = DecodeBackoff()
        lockKey = key
        self.sealed = nil
        phase = .open(book)
        return .opened
    }

    func lock() {
        context?.invalidate()
        context = nil
        lockKey = nil
        sealed = nil
        wipeFingerprint = nil
        phase = .locked
    }

    /// Also the way out when the contacts password is forgotten.
    func erase() {
        eraseEverything()
        phase = .open(ContactBook())
    }

    /// The wipe password typed where a picture's password goes. Contacts end
    /// up closed: opening them there would be an answer in itself.
    /// Returns whether it was the wipe password.
    func eraseIfWipePassword(_ password: String) async -> Bool {
        guard await duress.matches(password) else { return false }
        eraseEverything()
        lock()
        return true
    }

    private func eraseEverything() {
        duress.wipe()
        SensitivePasteboard.clear()
        backoff.state = DecodeBackoff()
        lockKey = nil
        sealed = nil
        wipeFingerprint = duress.fingerprint
    }

    /// The share extension can erase everything while the app is open next to
    /// it. What is still in memory here must not be used, let alone saved back.
    private func closeIfErasedElsewhere() {
        guard let wipeFingerprint, let now = duress.fingerprint, now != wipeFingerprint else { return }
        lock()
    }

    // MARK: - Changing

    func update(_ change: (inout ContactBook) throws -> Void) throws {
        try update(key: lockKey, change)
    }

    /// Memory follows the keychain, never the other way round.
    private func update(key: ContactVault.LockKey?, _ change: (inout ContactBook) throws -> Void) throws {
        closeIfErasedElsewhere()
        guard case .open(var book) = phase else { throw ContactBook.Failure.damaged }
        try change(&book)
        try storage.write(ContactVault.seal(book, with: key), to: .contacts, context: context)
        lockKey = key
        phase = .open(book)
    }

    // MARK: - Protection from coercion

    static let minPasswordLength = 8

    enum PasswordProblem: Error { case sameAsOther }

    func setPassword(_ password: String) async throws {
        guard book != nil else { throw ContactBook.Failure.damaged }
        guard await !duress.matches(password) else { throw PasswordProblem.sameAsOther }
        let key = try await Task.detached(priority: .userInitiated) {
            try ContactVault.LockKey(password: password)
        }.value
        try update(key: key) { _ in }
    }

    func removePassword() throws {
        try update(key: nil) { _ in }
        // It has no prompt to be typed into any more.
        clearWipePassword()
    }

    func clearWipePassword() {
        duress.clearPassword()
        wipeFingerprint = duress.fingerprint
    }

    func setWipePassword(_ password: String) async throws {
        guard let lockKey else { throw ContactBook.Failure.damaged }
        let isSame = try await Task.detached(priority: .userInitiated) {
            try ContactVault.LockKey(password: password, salt: lockKey.salt) == lockKey
        }.value
        guard !isSame else { throw PasswordProblem.sameAsOther }
        try await duress.setPassword(password)
        if book != nil { wipeFingerprint = duress.fingerprint }
    }

    // MARK: - Install

    /// The keychain outlives a deleted app. Contacts left by an earlier install
    /// are not this one's.
    ///
    /// Call only once the app is on screen. iOS can start it in advance while
    /// the device is still locked; defaults read as empty then, and this would
    /// take a working install for a new one.
    func prepare(defaults: UserDefaults = .standard) {
        if !defaults.bool(forKey: AppStorageKeys.contactsInstalled), duress.wipe() {
            defaults.set(true, forKey: AppStorageKeys.contactsInstalled)
        }
        duress.prepare()
    }
}
