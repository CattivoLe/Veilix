//
//  ContactTests.swift
//  VeilixTests
//
//  Key exchange, pictures locked for a contact, and how contacts are kept.
//

import CryptoKit
import LocalAuthentication
import XCTest
@testable import Veilix

/// Keys fixed for the tests, the same ones as in docs/FORMAT.md.
enum PairingVectors {
    static func privateKey(_ label: String) throws -> P256.KeyAgreement.PrivateKey {
        try P256.KeyAgreement.PrivateKey(rawRepresentation: Data(SHA256.hash(data: Data(label.utf8))))
    }

    static let offerText = "VEILIX:AQEEU-_OP8uUVePn-rKiaBiqDp3f-cs1ZUBPe0lXYGswXzHU7jeEK7Xkabc4Wo2icgssmNeBEpcTmGQMvPuUuMQUUQ"
    static let responseText = "VEILIX:AQKqk2u1xIH_ySQ5tJxt2G3YBHybWprESmNAoUjmnEQvApYAUkpGMwZlW7KBKtoafKvq0SERpqHnp3zkGw4gzm9D-qHs7VNYnxtUVirzd9uVo2I"

    static func keys(isInitiator: Bool) throws -> ContactPairing.Keys {
        let initiator = try privateKey("veilix test initiator")
        let responder = try privateKey("veilix test responder")
        let offer = ContactPairing.offer(initiator.publicKey)
        return try ContactPairing.keys(
            privateKey: isInitiator ? initiator : responder,
            offer: offer,
            response: ContactPairing.response(responder.publicKey, to: offer),
            isInitiator: isInitiator
        )
    }

    static func contact(_ name: String = "Маша", isInitiator: Bool) throws -> Contact {
        let keys = try keys(isInitiator: isInitiator)
        return Contact(name: name, send: keys.send, receive: keys.receive)
    }
}

final class ContactPairingTests: XCTestCase {
    private func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    func testVectors() throws {
        let offer = ContactPairing.offer(try PairingVectors.privateKey("veilix test initiator").publicKey)
        let response = ContactPairing.response(try PairingVectors.privateKey("veilix test responder").publicKey, to: offer)
        XCTAssertEqual(ContactPairing.text(offer), PairingVectors.offerText)
        XCTAssertEqual(ContactPairing.text(response), PairingVectors.responseText)

        let initiator = try PairingVectors.keys(isInitiator: true)
        let responder = try PairingVectors.keys(isInitiator: false)
        XCTAssertEqual(hex(initiator.send), "d53bd9af0606ef7416338d164db5115718a054f58655d9ee0febf35525ea302f")
        XCTAssertEqual(hex(initiator.receive), "d463a50653f6c2b46ed7ae429a8e2cb09c254b6b7f80a1cc4588afdcdfe424a9")
        XCTAssertEqual(initiator.send, responder.receive)
        XCTAssertEqual(initiator.receive, responder.send)
        XCTAssertEqual(try initiator.code(), "334108040832")
        XCTAssertEqual(try responder.code(), "334108040832")

        let keys = try StealthFormat.deriveKeys(secret: .contact(initiator.send), salt: Data(0..<16))
        func raw(_ key: SymmetricKey) -> String { hex(key.withUnsafeBytes { Data($0) }) }
        XCTAssertEqual(raw(keys.meta), "2ec8c438451aa09004f8a384161ca1b72016217df1649a7b70e81ad2a1189afa")
        XCTAssertEqual(raw(keys.body), "8c37ff710b1190e2540f6a2389a7b04e30e80b1a5f768f91138b3bff975aaf08")
        XCTAssertEqual(raw(keys.positions), "659185d10684668d6b0244ba6731783c89d72f573b98db2da9cd6200564f5c30")
    }

    func testTwoPhonesAgree() throws {
        var a = PairingSession(), b = PairingSession()
        try b.scan(a.qrText)
        try a.scan(b.qrText)
        let first = try XCTUnwrap(a.keys), second = try XCTUnwrap(b.keys)
        XCTAssertEqual(first.send, second.receive)
        XCTAssertEqual(first.receive, second.send)
        XCTAssertNotEqual(first.send, first.receive)
        XCTAssertEqual(try first.code(), try second.code())
        XCTAssertTrue(a.qrText.isEmpty)
    }

    func testSomeoneInTheMiddleChangesTheNumbers() throws {
        var a = PairingSession(), b = PairingSession(), toA = PairingSession(), toB = PairingSession()
        try b.scan(toB.qrText)
        try toA.scan(a.qrText)
        try a.scan(toA.qrText)
        try toB.scan(b.qrText)
        XCTAssertNotEqual(try XCTUnwrap(a.keys).code(), try XCTUnwrap(b.keys).code())
    }

    func testRefusesBadCodes() throws {
        func failure(_ text: String, line: UInt = #line, _ expected: ContactPairing.Failure) {
            var session = PairingSession()
            XCTAssertThrowsError(try session.scan(text), line: line) {
                XCTAssertEqual($0 as? ContactPairing.Failure, expected, line: line)
            }
            XCTAssertNil(session.keys, line: line)
        }
        var offer = ContactPairing.offer(P256.KeyAgreement.PrivateKey().publicKey)
        failure("", .foreign)
        failure("https://example.com", .foreign)
        failure("VEILIX:", .foreign)
        failure("VEILIX:!!!!", .foreign)
        failure("VEILIX:" + String(repeating: "A", count: 5000), .foreign)
        failure(ContactPairing.text(offer.dropLast()), .foreign)
        failure(ContactPairing.text(offer + [0]), .foreign)
        failure(ContactPairing.text(Data([2]) + offer.dropFirst()), .newerVersion)
        failure(ContactPairing.text(Data([1, 3]) + offer.dropFirst(2)), .foreign)
        failure(PairingVectors.responseText, .otherOffer)
        offer[66] ^= 1
        failure(ContactPairing.text(offer), .foreign)
        failure(ContactPairing.text(Data([1, 1, 4]) + Data(count: 64)), .foreign)
    }

    func testOwnCodeAndTwoAnswers() throws {
        var a = PairingSession(), b = PairingSession()
        XCTAssertThrowsError(try a.scan(a.qrText)) { XCTAssertEqual($0 as? ContactPairing.Failure, .ownCode) }
        let offerA = a.qrText, offerB = b.qrText
        try a.scan(offerB)
        try b.scan(offerA)
        XCTAssertThrowsError(try a.scan(b.qrText)) { XCTAssertEqual($0 as? ContactPairing.Failure, .bothAnswered) }
    }

    func testOfferExpires() throws {
        let start = Date()
        var a = PairingSession(now: start), b = PairingSession(now: start)
        let old = a.qrText
        try b.scan(old, now: start)
        XCTAssertThrowsError(try a.scan(b.qrText, now: start.addingTimeInterval(300)))
        a.refresh(now: start.addingTimeInterval(299))
        XCTAssertEqual(a.qrText, old)
        a.refresh(now: start.addingTimeInterval(300))
        XCTAssertNotEqual(a.qrText, old)
        XCTAssertThrowsError(try a.scan(b.qrText, now: start.addingTimeInterval(301))) {
            XCTAssertEqual($0 as? ContactPairing.Failure, .otherOffer)
        }
    }

    func testEveryAnswerHasANewKey() throws {
        let a = PairingSession()
        var b = PairingSession()
        try b.scan(a.qrText)
        let first = b.qrText
        try b.scan(a.qrText)
        XCTAssertNotEqual(b.qrText, first)
    }
}

final class ContactPictureTests: XCTestCase {
    private func options(_ encryption: EncryptionAlgorithm, _ key: Data) -> StegoOptions {
        StegoOptions(encryption: encryption, compression: .zlib, password: "", maxImageEdge: nil, contactKey: key)
    }

    private func text(_ result: SteganographyService.ContactDecoded) -> String? {
        if case .text(let text) = result.decoded.payload { return text }
        return nil
    }

    func testBothDirectionsAndCiphers() async throws {
        let mine = try PairingVectors.contact("Маша", isInitiator: true)
        let theirs = try PairingVectors.contact("Саша", isInitiator: false)
        for encryption in [EncryptionAlgorithm.aesGCM, .chaChaPoly] {
            let image = try await SteganographyService.encode(
                payload: .text("привет"), into: TestImages.photo(), options: options(encryption, mine.send)
            )
            let received = try await SteganographyService.decode(from: image, contacts: [theirs])
            XCTAssertEqual(text(received), "привет")
            XCTAssertEqual(received.decoded.encryption, encryption)
            XCTAssertEqual(received.contact.name, "Саша")
            XCTAssertFalse(received.isOwn)

            let own = try await SteganographyService.decode(from: image, contacts: [mine])
            XCTAssertTrue(own.isOwn)
        }
    }

    /// Pictures from the initiator to the responder, kept in test-vectors/ and
    /// read by both platforms.
    func testSharedVectors() async throws {
        let responder = try PairingVectors.contact(isInitiator: false)
        let aes = try await SteganographyService.decode(
            from: try await TestImages.fixture("v4-contact-aes"), contacts: [responder]
        )
        XCTAssertEqual(text(aes), "v4 contact from iOS")
        let chacha = try await SteganographyService.decode(
            from: try await TestImages.fixture("v4-contact-chacha"), contacts: [responder]
        )
        guard case .file(let name, let data) = await chacha.decoded.payload else { return XCTFail("Not a file") }
        XCTAssertEqual(name, "доклад.txt")
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "v4 contact file")
        XCTAssertEqual(chacha.decoded.encryption, .chaChaPoly)
        XCTAssertFalse(chacha.isOwn)
    }

    private func assertNothingMatches(_ image: UIImage, _ contacts: [Contact], line: UInt = #line) async {
        do {
            _ = try await SteganographyService.decode(from: image, contacts: contacts)
            XCTFail("Opened", line: line)
        } catch StegoError.wrongPasswordOrCorrupted {
        } catch {
            XCTFail("\(error)", line: line)
        }
    }

    func testOneAnswerForEverythingThatDoesNotOpen() async throws {
        let contact = try PairingVectors.contact(isInitiator: true)
        let stranger = Contact(name: "x", send: Data(count: 32), receive: Data(repeating: 1, count: 32))
        let forContact = try await SteganographyService.encode(
            payload: .text("a"), into: TestImages.photo(), options: options(.aesGCM, contact.send)
        )
        await assertNothingMatches(forContact, [stranger])
        await assertNothingMatches(forContact, [])
        await assertNothingMatches(TestImages.photo(), [contact])
        let withPassword = try await SteganographyService.encode(
            payload: .text("a"), into: TestImages.photo(),
            options: StegoOptions(encryption: .aesGCM, compression: .zlib, password: "pw", maxImageEdge: nil)
        )
        await assertNothingMatches(withPassword, [contact])
        do {
            _ = try await SteganographyService.decode(from: forContact, password: "pw")
            XCTFail("Opened with a password")
        } catch StegoError.wrongPasswordOrCorrupted { }
    }

    func testHundredContacts() async throws {
        let contact = try PairingVectors.contact(isInitiator: false)
        var all = (0..<99).map { _ in
            Contact(name: "x", send: CryptoService.randomBytes(count: 32), receive: CryptoService.randomBytes(count: 32))
        }
        all.append(contact)
        let key = try PairingVectors.keys(isInitiator: true).send
        let image = try await SteganographyService.encode(
            payload: .text("last"), into: TestImages.photo(), options: options(.aesGCM, key)
        )
        let result = try await SteganographyService.decode(from: image, contacts: all)
        XCTAssertEqual(text(result), "last")
        XCTAssertEqual(result.contact, contact)
    }

    /// The short first read must continue the same keystream.
    func testKeystreamGrowsInPlace() throws {
        let key = SymmetricKey(data: Data(repeating: 7, count: 32))
        var short = KeystreamRNG(key: key, firstRead: 64), full = KeystreamRNG(key: key)
        for _ in 0..<((1 << 17) + 20) { XCTAssertEqual(try short.next(), try full.next()) }
    }
}

/// Keeps items in memory and can fail on demand.
nonisolated final class FakeStorage: SecretStorage, @unchecked Sendable {
    struct Failure: Error { }
    var items: [SecretItem: Data] = [:]
    var log: [String] = []
    var failsOn: String?

    private func step(_ name: String) throws {
        log.append(name)
        if failsOn == name { throw Failure() }
    }

    func read(_ item: SecretItem, context: LAContext?) throws -> Data? { items[item] }
    func write(_ data: Data, to item: SecretItem, context: LAContext?) throws {
        try step("write \(item.rawValue)")
        items[item] = data
    }
    func delete(_ item: SecretItem) throws {
        try step("delete \(item.rawValue)")
        items[item] = nil
    }
}

@MainActor
final class ContactStoreTests: XCTestCase {
    private var storage = FakeStorage()
    private var folder = URL(fileURLWithPath: "")
    private var answer: Bool? = true

    override func setUp() async throws {
        storage = FakeStorage()
        answer = true
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeStore() -> ContactStore {
        ContactStore(
            storage: storage,
            backoff: DecodeBackoffStore(folder: folder, fileName: "contacts.json"),
            authenticate: { [unowned self] _ in self.answer }
        )
    }

    private func addContact(_ store: ContactStore, _ name: String = "Маша") throws {
        let keys = try PairingVectors.keys(isInitiator: true)
        try store.update { try $0.add(name: name, keys: keys) }
    }

    func testClosedUntilTheSystemAgrees() async throws {
        let store = makeStore()
        XCTAssertThrowsError(try addContact(store))
        answer = false
        await store.unlock()
        XCTAssertEqual(store.phase, .locked)
        answer = nil
        await store.unlock()
        XCTAssertEqual(store.phase, .unavailable)
        XCTAssertNil(storage.items[.contacts])
        answer = true
        await store.unlock()
        try addContact(store)
        store.lock()
        XCTAssertNil(store.book)
        await store.unlock()
        XCTAssertEqual(store.book?.contacts.map(\.name), ["Маша"])
    }

    func testStoredFormat() async throws {
        let store = makeStore()
        await store.unlock()
        try addContact(store)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(storage.items[.contacts])) as? [String: Any])
        XCTAssertEqual(json["v"] as? Int, 1)
        let contact = try XCTUnwrap((json["contacts"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(contact.keys), ["id", "name", "send", "receive"])
        XCTAssertEqual(contact["send"] as? String, try PairingVectors.keys(isInitiator: true).send.base64EncodedString())
    }

    func testNames() throws {
        let keys = try PairingVectors.keys(isInitiator: true)
        var book = ContactBook()
        try book.add(name: "  Маша \n", keys: keys)
        XCTAssertEqual(book.contacts[0].name, "Маша")
        for bad in ["", "   ", String(repeating: "я", count: 41), "a\u{202E}b", "a\u{7}b"] {
            XCTAssertThrowsError(try book.add(name: bad, keys: keys)) { XCTAssertEqual($0 as? ContactBook.Failure, .nameInvalid) }
        }
        XCTAssertThrowsError(try book.add(name: "МАША", keys: keys)) { XCTAssertEqual($0 as? ContactBook.Failure, .nameTaken) }
        try book.rename(book.contacts[0].id, to: "маша")
        for i in 1..<100 { try book.add(name: "n\(i)", keys: keys) }
        XCTAssertThrowsError(try book.add(name: "last", keys: keys)) { XCTAssertEqual($0 as? ContactBook.Failure, .full) }
    }

    func testNewerFormatIsLeftAlone() async throws {
        let newer = Data(#"{"v":2,"people":[]}"#.utf8)
        storage.items[.contacts] = newer
        let store = makeStore()
        await store.unlock()
        XCTAssertEqual(store.phase, .newerVersion)
        XCTAssertThrowsError(try addContact(store))
        XCTAssertEqual(storage.items[.contacts], newer)
    }

    func testFailedSaveChangesNothing() async throws {
        let store = makeStore()
        await store.unlock()
        try addContact(store)
        storage.failsOn = "write contacts"
        XCTAssertThrowsError(try addContact(store, "Петя"))
        XCTAssertEqual(store.book?.contacts.count, 1)
    }

    func testDeletingRemovesTheKeys() async throws {
        let store = makeStore()
        await store.unlock()
        try addContact(store)
        let id = try XCTUnwrap(store.book?.contacts.first?.id)
        try store.update { $0.remove(id) }
        let saved = String(decoding: try XCTUnwrap(storage.items[.contacts]), as: UTF8.self)
        XCTAssertEqual(saved.contains("send"), false)
    }

    // MARK: - Protection from coercion

    private func protected() async throws -> ContactStore {
        let store = makeStore()
        store.duress.prepare()
        await store.unlock()
        try addContact(store)
        try await store.setPassword("contacts-1")
        try await store.setWipePassword("wipe-everything")
        store.lock()
        await store.unlock()
        XCTAssertEqual(store.phase, .needsPassword)
        return store
    }

    func testContactsPassword() async throws {
        let store = try await protected()
        XCTAssertFalse(String(decoding: try XCTUnwrap(storage.items[.contacts]), as: UTF8.self).contains("contacts"))
        let wrong = await store.submit(password: "nope")
        XCTAssertEqual(wrong, .wrong)
        let right = await store.submit(password: "contacts-1")
        XCTAssertEqual(right, .opened)
        try addContact(store, "Петя")
        store.lock()
        await store.unlock()
        XCTAssertEqual(store.phase, .needsPassword)
    }

    func testPasswordsMustDiffer() async throws {
        let store = try await protected()
        _ = await store.submit(password: "contacts-1")
        do { try await store.setWipePassword("contacts-1"); XCTFail("Accepted") } catch ContactStore.PasswordProblem.sameAsOther { }
        do { try await store.setPassword("wipe-everything"); XCTFail("Accepted") } catch ContactStore.PasswordProblem.sameAsOther { }
    }

    func testTurningOffAlsoDropsTheWipePassword() async throws {
        let store = try await protected()
        _ = await store.submit(password: "contacts-1")
        try store.removePassword()
        let matches = await store.duress.matches("wipe-everything")
        XCTAssertFalse(matches)
        XCTAssertNotNil(storage.items[.wipeCheck])
    }

    func testWipeAnswersWithAnEmptyList() async throws {
        let store = try await protected()
        let result = await store.submit(password: "wipe-everything")
        XCTAssertEqual(result, .erased)
        XCTAssertEqual(store.phase, .open(ContactBook()))
        XCTAssertNil(storage.items[.contacts])
        XCTAssertNil(storage.items[.wipeMarker])
        let again = await store.duress.matches("wipe-everything")
        XCTAssertFalse(again)
        XCTAssertFalse(store.hasPassword)
    }

    /// The share extension erased everything while the app had contacts open.
    func testErasedElsewhere() async throws {
        let store = try await protected()
        _ = await store.submit(password: "contacts-1")
        DuressGuard(storage: storage).wipe()
        XCTAssertThrowsError(try addContact(store, "Петя"))
        XCTAssertNil(storage.items[.contacts])
        XCTAssertEqual(store.phase, .locked)
        await store.unlock()
        XCTAssertEqual(store.phase, .open(ContactBook()))
    }

    func testChangingTheWipePasswordKeepsContactsOpen() async throws {
        let store = try await protected()
        _ = await store.submit(password: "contacts-1")
        try await store.setWipePassword("another-wipe")
        try addContact(store, "Петя")
        store.clearWipePassword()
        try addContact(store, "Вася")
        XCTAssertEqual(store.book?.contacts.count, 3)
    }

    func testWipeWorksDuringTheDelay() async throws {
        let store = try await protected()
        for _ in 0..<3 { _ = await store.submit(password: "nope") }
        guard case .tooEarly = await store.submit(password: "contacts-1") else { return XCTFail("No delay") }
        let result = await store.submit(password: "wipe-everything")
        XCTAssertEqual(result, .erased)
    }

    func testCheckLooksTheSameSetOrNot() async throws {
        let guardian = DuressGuard(storage: storage)
        guardian.prepare()
        let before = try XCTUnwrap(guardian.fingerprint)
        guardian.prepare()
        XCTAssertEqual(guardian.fingerprint, before)
        try await guardian.setPassword("wipe-everything")
        XCTAssertEqual(try XCTUnwrap(guardian.fingerprint).count, before.count)
        XCTAssertEqual(Set(storage.items.keys), [.wipeCheck])
        let decomposed = "wipe-й-пароль".decomposedStringWithCanonicalMapping
        try await guardian.setPassword(decomposed.precomposedStringWithCanonicalMapping)
        let matches = await guardian.matches(decomposed)
        XCTAssertTrue(matches)
    }

    func testInterruptedWipeIsFinishedAtLaunch() async throws {
        for step in ["delete contacts", "write wipeCheck", "delete wipeMarker"] {
            storage = FakeStorage()
            let store = try await protected()
            storage.failsOn = step
            store.duress.wipe()
            storage.failsOn = nil
            XCTAssertNotNil(storage.items[.wipeMarker], step)
            store.duress.prepare()
            XCTAssertNil(storage.items[.contacts], step)
            XCTAssertNil(storage.items[.wipeMarker], step)
            let matches = await store.duress.matches("wipe-everything")
            XCTAssertFalse(matches, step)
        }
        XCTAssertEqual(storage.log.suffix(4), ["write wipeMarker", "delete contacts", "write wipeCheck", "delete wipeMarker"])
    }

    /// The real keychain, through the group shared with the extension.
    func testKeychain() throws {
        let keychain = KeychainStorage()
        try keychain.delete(.wipeMarker)
        XCTAssertNil(try keychain.read(.wipeMarker, context: nil))
        try keychain.write(Data([1]), to: .wipeMarker, context: nil)
        try keychain.write(Data([2]), to: .wipeMarker, context: nil)
        XCTAssertEqual(try keychain.read(.wipeMarker, context: nil), Data([2]))
        try keychain.delete(.wipeMarker)
        XCTAssertNil(try keychain.read(.wipeMarker, context: nil))
    }

    func testWipePasswordInAPicturesField() async throws {
        let store = try await protected()
        let wrong = await store.eraseIfWipePassword("nope")
        XCTAssertFalse(wrong)
        XCTAssertNotNil(storage.items[.contacts])
        let erased = await store.eraseIfWipePassword("wipe-everything")
        XCTAssertTrue(erased)
        XCTAssertNil(storage.items[.contacts])
        // Closed, not open and empty: that would tell.
        XCTAssertEqual(store.phase, .locked)
    }

    func testContactsOfADeletedInstall() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "contacts-test"))
        defaults.removePersistentDomain(forName: "contacts-test")
        storage.items[.contacts] = Data("old".utf8)
        makeStore().prepare(defaults: defaults)
        XCTAssertNil(storage.items[.contacts])
        storage.items[.contacts] = Data("new".utf8)
        makeStore().prepare(defaults: defaults)
        XCTAssertNotNil(storage.items[.contacts])
    }
}

final class InvitationTests: XCTestCase {
    /// The invitation carries the link and nothing that varies from person to person.
    func testMessageInEveryLanguage() throws {
        for language in ["en", "ru", "sr", "ja", "zh-Hans"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let key = "Get Veilix, we can use it to write to each other in secret: %@"
            let format = bundle.localizedString(forKey: key, value: "missing", table: nil)
            XCTAssertNotEqual(format, "missing", language)
            XCTAssertTrue(String(format: format, Invitation.link).hasSuffix("https://veilixlab.com/get"), language)
        }
        XCTAssertTrue(Invitation.message.hasSuffix(Invitation.link))
        XCTAssertEqual(Invitation.link, "https://" + Invitation.address)
    }

    func testCodeHoldsTheLink() throws {
        let code = try XCTUnwrap(QRCodeView.image(for: Invitation.link)?.cgImage)
        let image = CIImage(cgImage: code).transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil))
        let found = detector.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(found, [Invitation.link])
    }
}
