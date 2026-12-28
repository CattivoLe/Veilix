//
//  StealthFormatTests.swift
//  VeilixTests
//
//  Format v4: whatever a password protects must not be recognizable without it.
//

import CryptoKit
import UIKit
import XCTest
@testable import Veilix

final class StealthFormatTests: XCTestCase {
    private func embed(
        _ payload: Payload = .text("secret"),
        into image: UIImage = TestImages.photo(),
        options: StegoOptions = .testing(.aesGCM, password: "pw")
    ) async throws -> UIImage {
        let embedded = try await SteganographyService.encode(
            payload: payload,
            into: image,
            options: options
        )
        return TestImages.throughPNG(embedded)
    }

    /// The first 43 bytes, where the marked format keeps its header.
    private func headerBytes(of image: UIImage) throws -> [UInt8] {
        let pixels = try XCTUnwrap(image.pixelData()).data
        var bytes = [UInt8](repeating: 0, count: PayloadHeader.size)
        for bit in 0..<PayloadHeader.bitSize {
            let value = pixels[SteganographyService.byteIndex(forRGBOffset: bit)] & 1
            bytes[bit / 8] = (bytes[bit / 8] << 1) | value
        }
        return bytes
    }

    // MARK: Nothing gives it away

    func testNoMarkerInTheImage() async throws {
        for encryption in [EncryptionAlgorithm.aesGCM, .chaChaPoly] {
            let image = try await embed(options: .testing(encryption, password: "pw"))
            let header = try headerBytes(of: image)
            XCTAssertNotEqual(Array(header[0..<4]), PayloadHeader.magic)
        }
    }

    func testProbeSeesNothingWithoutPassword() async throws {
        let image = try await embed()
        let probe = await SteganographyService.probe(image)
        XCTAssertFalse(probe.hasHiddenData)
        XCTAssertNil(probe.encryption)
        XCTAssertNil(probe.compression)
        XCTAssertFalse(probe.requiresPassword)
    }

    func testEmptyPasswordFindsNothing() async throws {
        let image = try await embed()
        await assertThrows(.noHiddenData) {
            _ = try await SteganographyService.decode(from: image, password: "")
        }
    }

    func testPlainPhotoAndWrongPasswordFailTheSameWay() async throws {
        let protected = try await embed()
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(from: protected, password: "wrong")
        }
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(from: TestImages.photo(), password: "pw")
        }
    }

    func testUnencryptedPayloadStaysFindable() async throws {
        let image = try await embed(options: .testing(.none))
        let probe = await SteganographyService.probe(image)
        XCTAssertTrue(probe.hasHiddenData)
        XCTAssertEqual(probe.encryption, EncryptionAlgorithm.none)
    }

    func testSaltIsNewForEveryImage() async throws {
        let first = await SteganographyService.probe(try await embed())
        let second = await SteganographyService.probe(try await embed())
        XCTAssertNotNil(first.salt)
        XCTAssertNotEqual(first.salt, second.salt)
    }

    /// LSB replacement evens out each pair of values (2i, 2i+1), which is what
    /// the classic chi-square attack measures. LSB matching must not.
    func testHistogramKeepsItsShape() async throws {
        let width = 200, height = 200
        var rng = SplitMix64(seed: 21)
        var cover = [UInt8](repeating: 255, count: width * height * 4)
        for i in 0..<(width * height) {
            for channel in 0..<3 {
                cover[i * 4 + channel] = UInt8(truncatingIfNeeded: rng.next()) & 0xFC
            }
        }
        let image = UIImage.from(pixelData: cover, width: width, height: height, scale: 1)!

        var payloadRNG = SplitMix64(seed: 22)
        let bytes = Data((0..<10_000).map { _ in UInt8(truncatingIfNeeded: payloadRNG.next()) })
        let payload = Payload.file(name: "x", data: bytes)

        func pairImbalance(_ image: UIImage) throws -> Double {
            var histogram = [Int](repeating: 0, count: 256)
            let pixels = try XCTUnwrap(image.pixelData()).data
            for i in stride(from: 0, to: pixels.count, by: 4) {
                for channel in 0..<3 { histogram[Int(pixels[i + channel])] += 1 }
            }
            var chi = 0.0
            for even in stride(from: 0, to: 256, by: 2) {
                let total = histogram[even] + histogram[even + 1]
                guard total > 0 else { continue }
                let difference = Double(histogram[even] - histogram[even + 1])
                chi += difference * difference / Double(total)
            }
            return chi
        }

        let matched = try await embed(payload, into: image, options: .testing(.aesGCM, .none, password: "pw"))
        let replaced = try await embed(payload, into: image, options: .testing(.none, .none))
        let matchedImbalance = try pairImbalance(matched)
        let replacedImbalance = try pairImbalance(replaced)
        XCTAssertGreaterThan(matchedImbalance, replacedImbalance * 2)
    }

    // MARK: Integrity

    func testChangedBitsAreDetected() async throws {
        // Filled almost completely, so a changed bit is nearly certain to land
        // in the payload.
        let image = TestImages.photo(width: 64, height: 64)
        var rng = SplitMix64(seed: 5)
        let bytes = Data((0..<1200).map { _ in UInt8(truncatingIfNeeded: rng.next()) })
        let embedded = try await embed(
            .file(name: "x", data: bytes),
            into: image,
            options: .testing(.aesGCM, .none, password: "pw")
        )

        var raw = try XCTUnwrap(embedded.pixelData())
        for i in stride(from: 0, to: raw.data.count, by: 400) where i % 4 != 3 {
            raw.data[i] ^= 1
        }
        let tampered = UIImage.from(pixelData: raw.data, width: raw.width, height: raw.height, scale: 1)!
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(from: tampered, password: "pw")
        }
    }

    // MARK: Passwords

    func testPasswordInAnyUnicodeFormOpensTheImage() async throws {
        let composed = "й".precomposedStringWithCanonicalMapping
        let decomposed = "й".decomposedStringWithCanonicalMapping
        XCTAssertNotEqual(Array(composed.utf8), Array(decomposed.utf8))

        let image = try await embed(options: .testing(.aesGCM, password: composed))
        let payload = try await SteganographyService.decode(from: image, password: decomposed)
        XCTAssertEqual(payload.textValue, "secret")
    }

    // MARK: Capacity

    /// The indicator in `MainView` promises this much. It must really fit.
    func testAdvertisedCapacityFits() async throws {
        let width = 64, height = 64
        let advertised = max(0, width * height * 3 - PayloadHeader.bitSize) * 9 / 10 / 8
        let text = String(repeating: "a", count: advertised - 1 - StealthFormat.tagSize)

        let image = try await embed(
            .text(text),
            into: TestImages.photo(width: width, height: height),
            options: .testing(.aesGCM, .none, password: "pw")
        )
        let payload = try await SteganographyService.decode(from: image, password: "pw")
        XCTAssertEqual(payload.textValue, text)
    }

    func testTinyImageIsRejected() async throws {
        await assertThrows(.messageTooLarge) {
            _ = try await embed(into: TestImages.photo(width: 4, height: 4))
        }
    }

    func testPlainTinyImageFailsCleanly() async throws {
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(
                from: TestImages.photo(width: 12, height: 12),
                password: "pw"
            )
        }
    }

    // MARK: Test vectors

    /// These files are part of the format. A failure here means the format
    /// changed and existing images no longer open. Fix the code, not the files.
    func testGoldenAES() async throws {
        let image = try TestImages.fixture("v4-aes")
        let payload = try await SteganographyService.decode(from: image, password: "пароль")
        XCTAssertEqual(payload.textValue, "v4 golden AES")
    }

    func testGoldenChaChaFile() async throws {
        let image = try TestImages.fixture("v4-chacha")
        let payload = try await SteganographyService.decode(from: image, password: "pw2")
        guard case .file(let name, let data) = payload else {
            return XCTFail("Expected a file")
        }
        XCTAssertEqual(name, "доклад.txt")
        XCTAssertEqual(data, Data("v4 golden file".utf8))
    }

    func testGoldenImagesHaveNoMarker() async throws {
        for name in ["v4-aes", "v4-chacha"] {
            let probe = await SteganographyService.probe(try TestImages.fixture(name))
            XCTAssertFalse(probe.hasHiddenData, name)
        }
    }
}

final class KeystreamRNGTests: XCTestCase {
    private func values(_ count: Int, key: SymmetricKey) throws -> [UInt64] {
        var rng = KeystreamRNG(key: key)
        return try (0..<count).map { _ in try rng.next() }
    }

    /// 131,072 values span exactly 1 MiB, so this crosses into the next chunk.
    func testSameKeyGivesSameStreamAcrossChunks() throws {
        let key = SymmetricKey(data: Data(repeating: 7, count: 32))
        let first = try values(140_000, key: key)
        let second = try values(140_000, key: key)
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first[0], first[131_072])
    }

    func testDifferentKeyGivesDifferentStream() throws {
        let first = try values(8, key: SymmetricKey(data: Data(repeating: 7, count: 32)))
        let second = try values(8, key: SymmetricKey(data: Data(repeating: 8, count: 32)))
        XCTAssertNotEqual(first, second)
    }

    /// Pins the construction in docs/FORMAT.md: the keystream is AES-CTR, so a
    /// value must match what any other AES-GCM implementation produces.
    func testStreamMatchesDocumentedConstruction() throws {
        let key = SymmetricKey(data: Data(repeating: 7, count: 32))
        let nonce = try AES.GCM.Nonce(data: Data(count: 12))
        let sealed = try AES.GCM.seal(Data(count: 16), using: key, nonce: nonce)
        let expected = sealed.ciphertext.prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        XCTAssertEqual(try values(1, key: key)[0], expected)
    }
}

final class PositionSetTests: XCTestCase {
    func testInsertReportsWhetherPositionWasFree() {
        var set = PositionSet(count: 200)
        for position in [0, 63, 64, 199] {
            XCTAssertTrue(set.insert(position))
            XCTAssertFalse(set.insert(position))
        }
        XCTAssertTrue(set.insert(1))
    }
}
