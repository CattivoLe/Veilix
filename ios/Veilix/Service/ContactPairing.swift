//
//  ContactPairing.swift
//  Veilix
//
//  Key exchange between two people who show each other a QR code. The codes
//  hold only public keys, so a photo of one gives nothing away. Someone in the
//  middle who swaps the codes ends up with different numbers on the two phones,
//  which is why people compare them. Full specification: docs/FORMAT.md.
//

import CryptoKit
import Foundation

nonisolated enum ContactPairing {
    enum Failure: Error, Equatable {
        /// Not a Veilix code, or a damaged one.
        case foreign
        case newerVersion
        case ownCode
        /// An answer to a code this phone isn't showing any more.
        case otherOffer
        /// Both people scanned an offer, so both phones are answering.
        case bothAnswered
    }

    /// What the two phones agreed on. `send` seals pictures for the other
    /// person, `receive` opens theirs.
    struct Keys: Equatable, Sendable {
        var send: Data
        var receive: Data
        fileprivate var transcript: Data

        /// Twelve digits for people to compare. Slow to compute on purpose:
        /// someone in the middle has to search for a match while the code on
        /// the screen is still valid.
        func code() throws -> String {
            let bytes = try CryptoService.pbkdf2(
                password: transcript,
                salt: Data("veilix.pair.v1.code".utf8),
                rounds: StealthFormat.kdfRounds,
                count: 8
            )
            let number = bytes.reduce(UInt64(0)) { $0 << 8 | UInt64($1) } % 1_000_000_000_000
            let digits = String(number)
            return String(repeating: "0", count: 12 - digits.count) + digits
        }
    }

    private static let prefix = "VEILIX:"
    private static let version: UInt8 = 1
    private static let offerType: UInt8 = 1
    private static let responseType: UInt8 = 2
    private static let pointSize = 65
    private static let offerIDSize = 16

    enum Message: Equatable {
        case offer(Data)
        case response(Data, offerID: Data)
    }

    // MARK: - Messages

    static func offer(_ key: P256.KeyAgreement.PublicKey) -> Data {
        Data([version, offerType]) + key.x963Representation
    }

    static func response(_ key: P256.KeyAgreement.PublicKey, to offer: Data) -> Data {
        Data([version, responseType]) + offerID(of: offer) + key.x963Representation
    }

    static func offerID(of offer: Data) -> Data {
        Data(SHA256.hash(data: offer)).prefix(offerIDSize)
    }

    static func text(_ message: Data) -> String {
        prefix + message.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func parse(_ text: String) throws -> Message {
        guard text.hasPrefix(prefix), text.count <= 256 else { throw Failure.foreign }
        var base64 = text.dropFirst(prefix.count)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64), data.count >= 2 else { throw Failure.foreign }
        guard data[0] == version else { throw Failure.newerVersion }

        let message: Message
        switch (data[1], data.count) {
        case (offerType, 2 + pointSize):
            message = .offer(data)
        case (responseType, 2 + offerIDSize + pointSize):
            message = .response(data, offerID: data[2..<2 + offerIDSize])
        default:
            throw Failure.foreign
        }
        _ = try publicKey(in: data)
        return message
    }

    /// CryptoKit refuses a point that isn't on the curve.
    private static func publicKey(in message: Data) throws -> P256.KeyAgreement.PublicKey {
        do {
            return try P256.KeyAgreement.PublicKey(x963Representation: message.suffix(pointSize))
        } catch {
            throw Failure.foreign
        }
    }

    // MARK: - Keys

    static func keys(
        privateKey: P256.KeyAgreement.PrivateKey,
        offer: Data,
        response: Data,
        isInitiator: Bool
    ) throws -> Keys {
        let other = try publicKey(in: isInitiator ? response : offer)
        let shared = try privateKey.sharedSecretFromKeyAgreement(with: other)
        let transcript = Data(SHA256.hash(data: offer + response))
        func derive(_ label: String) -> Data {
            shared.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: transcript,
                sharedInfo: Data(label.utf8),
                outputByteCount: CryptoService.keySize
            ).withUnsafeBytes { Data($0) }
        }
        let fromInitiator = derive("veilix.pair.v1.initiator-to-responder")
        let fromResponder = derive("veilix.pair.v1.responder-to-initiator")
        return Keys(
            send: isInitiator ? fromInitiator : fromResponder,
            receive: isInitiator ? fromResponder : fromInitiator,
            transcript: transcript
        )
    }
}

/// One exchange, from the first code on the screen to the agreed keys. Private
/// keys live only here and go away with it.
nonisolated struct PairingSession {
    /// Short, so there's little time to search for matching numbers.
    static let offerLifetime: TimeInterval = 5 * 60

    enum State {
        case offering
        case answered(ContactPairing.Keys)
        case completed(ContactPairing.Keys)
    }

    private(set) var state: State = .offering
    /// What this phone shows. Empty once the exchange is complete.
    private(set) var qrText = ""
    private(set) var expiresAt = Date.distantFuture

    private var privateKey: P256.KeyAgreement.PrivateKey?
    private var offer = Data()

    init(now: Date = Date()) {
        makeOffer(now: now)
    }

    private mutating func makeOffer(now: Date) {
        let key = P256.KeyAgreement.PrivateKey()
        privateKey = key
        offer = ContactPairing.offer(key.publicKey)
        qrText = ContactPairing.text(offer)
        expiresAt = now.addingTimeInterval(Self.offerLifetime)
        state = .offering
    }

    /// Replaces a code that has been on the screen too long.
    mutating func refresh(now: Date = Date()) {
        guard case .offering = state, now >= expiresAt else { return }
        makeOffer(now: now)
    }

    mutating func scan(_ text: String, now: Date = Date()) throws {
        let message = try ContactPairing.parse(text)
        switch (state, message) {
        case (.completed, _):
            return
        case (_, .offer(let theirs)):
            guard theirs != offer else { throw ContactPairing.Failure.ownCode }
            // A new key for every answer: the numbers would be easier to forge
            // if this key were known before the other one was fixed.
            let key = P256.KeyAgreement.PrivateKey()
            let response = ContactPairing.response(key.publicKey, to: theirs)
            let keys = try ContactPairing.keys(
                privateKey: key, offer: theirs, response: response, isInitiator: false
            )
            privateKey = nil
            offer = Data()
            expiresAt = .distantFuture
            qrText = ContactPairing.text(response)
            state = .answered(keys)
        case (.answered, .response):
            throw ContactPairing.Failure.bothAnswered
        case (.offering, .response(let response, let offerID)):
            guard now < expiresAt, offerID == ContactPairing.offerID(of: offer), let privateKey else {
                throw ContactPairing.Failure.otherOffer
            }
            let keys = try ContactPairing.keys(
                privateKey: privateKey, offer: offer, response: response, isInitiator: true
            )
            self.privateKey = nil
            expiresAt = .distantFuture
            qrText = ""
            state = .completed(keys)
        }
    }

    var keys: ContactPairing.Keys? {
        switch state {
        case .offering: return nil
        case .answered(let keys), .completed(let keys): return keys
        }
    }
}
