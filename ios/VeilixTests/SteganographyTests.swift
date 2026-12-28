//
//  SteganographyTests.swift
//  VeilixTests
//
//  End-to-end behaviour through the real pipeline, including the PNG round trip
//  that an exported image goes through.
//

import UIKit
import XCTest
@testable import Veilix

final class GoldenImageTests: XCTestCase {
    /// These files were written by earlier builds. If one stops opening, images
    /// people already have stopped opening too.
    func testUnencryptedV3ImageFromFirstRelease() async throws {
        let image = try TestImages.fixture("v3-plain-cat")
        let payload = try await SteganographyService.decode(from: image, password: "")
        XCTAssertEqual(payload.textValue, "Просто проверочный текст")
    }

    func testEncryptedV3Text() async throws {
        let image = try TestImages.fixture("v3-aes")
        let payload = try await SteganographyService.decode(from: image, password: "пароль")
        XCTAssertEqual(payload.textValue, "legacy-aes")
    }

    func testEncryptedV3File() async throws {
        let image = try TestImages.fixture("v3-chacha")
        let payload = try await SteganographyService.decode(from: image, password: "pw2")
        guard case .file(let name, let data) = payload else {
            return XCTFail("Expected a file")
        }
        XCTAssertEqual(name, "доклад.txt")
        XCTAssertEqual(data, Data("legacy-file".utf8))
    }

    func testUnencryptedV3WithoutPassword() async throws {
        let image = try TestImages.fixture("v3-plain")
        let payload = try await SteganographyService.decode(from: image, password: "")
        XCTAssertEqual(payload.textValue, "legacy-plain")
    }

    func testUnencryptedV3KeyedToLeftoverPassword() async throws {
        let image = try TestImages.fixture("v3-stale")
        let payload = try await SteganographyService.decode(from: image, password: "stale")
        XCTAssertEqual(payload.textValue, "legacy-stale")
    }

    func testEncryptedV3RejectsWrongPassword() async throws {
        let image = try TestImages.fixture("v3-aes")
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(from: image, password: "nope")
        }
    }

    func testProbeRecognizesMarkedImage() async throws {
        let image = try TestImages.fixture("v3-aes")
        let probe = await SteganographyService.probe(image)
        XCTAssertTrue(probe.hasHiddenData)
        XCTAssertEqual(probe.encryption, .aesGCM)
        XCTAssertEqual(probe.compression, .lzfse)
        XCTAssertTrue(probe.requiresPassword)
    }
}

final class RoundTripTests: XCTestCase {
    private func assertRoundTrip(
        image: UIImage = TestImages.photo(),
        options: StegoOptions,
        decodePassword: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let text = "секрет \(options.encryption.rawValue)/\(options.compression.rawValue)"
        let embedded = try await SteganographyService.encode(
            payload: .text(text),
            into: image,
            options: options
        )
        let payload = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: decodePassword
        )
        XCTAssertEqual(payload.textValue, text, file: file, line: line)
    }

    func testEveryAlgorithmCombination() async throws {
        for encryption in EncryptionAlgorithm.allCases {
            for compression in CompressionAlgorithm.allCases {
                let password = encryption == .none ? "" : "pässwörd"
                try await assertRoundTrip(
                    options: .testing(encryption, compression, password: password),
                    decodePassword: password
                )
            }
        }
    }

    func testFileKeepsNameAndContent() async throws {
        let bytes = Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let embedded = try await SteganographyService.encode(
            payload: .file(name: "отчёт 2026.pdf", data: bytes),
            into: TestImages.photo(),
            options: .testing(.aesGCM, password: "pw")
        )
        let payload = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: "pw"
        )
        guard case .file(let name, let data) = payload else {
            return XCTFail("Expected a file")
        }
        XCTAssertEqual(name, "отчёт 2026.pdf")
        XCTAssertEqual(data, bytes)
    }

    // MARK: Transparency

    func testFullyTransparentImage() async throws {
        try await assertRoundTrip(
            image: TestImages.transparent { _, _ in 0 },
            options: .testing(.aesGCM, password: "pw"),
            decodePassword: "pw"
        )
    }

    func testSemiTransparentImage() async throws {
        try await assertRoundTrip(
            image: TestImages.transparent { _, _ in 128 },
            options: .testing(.aesGCM, password: "pw"),
            decodePassword: "pw"
        )
    }

    func testLogoWithTransparentCorners() async throws {
        try await assertRoundTrip(
            image: TestImages.transparent { x, y in
                (x - 64) * (x - 64) + (y - 64) * (y - 64) < 50 * 50 ? 255 : 0
            },
            options: .testing(.none),
            decodePassword: ""
        )
    }

    // MARK: Leftover passwords with "No encryption"

    func testSenderHasLeftoverPassword() async throws {
        try await assertRoundTrip(
            options: .testing(.none, password: "leftover"),
            decodePassword: ""
        )
    }

    func testRecipientHasLeftoverPassword() async throws {
        try await assertRoundTrip(
            options: .testing(.none),
            decodePassword: "leftover"
        )
    }

    // MARK: Failure modes

    func testWrongPasswordIsRejected() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .text("x"),
            into: TestImages.photo(),
            options: .testing(.chaChaPoly, password: "right")
        )
        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(
                from: TestImages.throughPNG(embedded),
                password: "wrong"
            )
        }
    }

    func testPayloadLargerThanImageIsRejected() async throws {
        let tooBig = Data((0..<20_000).map { UInt8(truncatingIfNeeded: $0 &* 197) })
        for encryption in EncryptionAlgorithm.allCases {
            let password = encryption == .none ? "" : "pw"
            await assertThrows(.messageTooLarge) {
                _ = try await SteganographyService.encode(
                    payload: .file(name: "big", data: tooBig),
                    into: TestImages.photo(width: 64, height: 64),
                    options: .testing(encryption, .none, password: password)
                )
            }
        }
    }

    func testEncryptedEmbedNeedsPassword() async throws {
        await assertThrows(.passwordRequired) {
            _ = try await SteganographyService.encode(
                payload: .text("x"),
                into: TestImages.photo(),
                options: .testing(.aesGCM)
            )
        }
    }
}

final class PayloadSafetyTests: XCTestCase {
    func testHostileFileNamesBecomeOnePlainComponent() {
        let cases = [
            "../../Library/Preferences/evil.plist",
            "/etc/passwd",
            "..",
            ".",
            "a/b\\c:d",
            "\u{202E}txt.exe",
            "  .hidden  ",
            ""
        ]
        let folder = URL(fileURLWithPath: "/private/tmp/x")
        for raw in cases {
            let name = PayloadEnvelope.sanitizedFileName(raw)
            XCTAssertFalse(name.isEmpty, raw)
            XCTAssertFalse(name.contains("/"), raw)
            XCTAssertFalse(name.contains("\\"), raw)
            XCTAssertFalse(name.hasPrefix("."), raw)
            XCTAssertFalse(name.unicodeScalars.contains("\u{202E}"), raw)
            XCTAssertEqual(
                folder.appendingPathComponent(name).standardized.deletingLastPathComponent().path,
                folder.path,
                raw
            )
        }
    }

    func testOrdinaryFileNameIsUntouched() {
        XCTAssertEqual(PayloadEnvelope.sanitizedFileName("отчёт 2026.pdf"), "отчёт 2026.pdf")
    }

    func testDecodedFileNameIsSanitized() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .file(name: "../../evil", data: Data([1])),
            into: TestImages.photo(),
            options: .testing(.none)
        )
        let payload = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: ""
        )
        guard case .file(let name, _) = payload else { return XCTFail("Expected a file") }
        XCTAssertFalse(name.contains("/"))
    }

    func testDecompressionBombIsRefused() throws {
        let size = CompressionService.maxDecompressedSize + 1024 * 1024
        for algorithm in [CompressionAlgorithm.zlib, .lzfse, .lzma] {
            let bomb = try CompressionService.compress(Data(count: size), using: algorithm)
            XCTAssertThrowsError(try CompressionService.decompress(bomb, using: algorithm))
        }
    }

    func testBrokenCompressedDataFails() throws {
        let original = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        for algorithm in [CompressionAlgorithm.zlib, .lzfse, .lzma] {
            let packed = try CompressionService.compress(original, using: algorithm)
            let unpacked = try? CompressionService.decompress(
                Data(packed.prefix(packed.count / 2)),
                using: algorithm
            )
            XCTAssertNotEqual(unpacked, original)
        }
    }
}

final class TempExportStoreTests: XCTestCase {
    override func tearDown() {
        TempExportStore.removeAll()
        super.tearDown()
    }

    func testSameNameDoesNotCollide() throws {
        let first = try TempExportStore.write(Data("a".utf8), fileName: "same.txt")
        let second = try TempExportStore.write(Data("b".utf8), fileName: "same.txt")
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try Data(contentsOf: first), Data("a".utf8))
        XCTAssertEqual(try Data(contentsOf: second), Data("b".utf8))
    }

    func testRemoveDeletesOnlyThatExport() throws {
        let first = try TempExportStore.write(Data("a".utf8), fileName: "one.txt")
        let second = try TempExportStore.write(Data("b".utf8), fileName: "two.txt")
        TempExportStore.remove(first)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path))
    }

    func testRemoveAllClearsLeftovers() throws {
        let file = try TempExportStore.write(Data("a".utf8), fileName: "one.txt")
        TempExportStore.removeAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
