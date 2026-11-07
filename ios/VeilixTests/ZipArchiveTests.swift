//
//  ZipArchiveTests.swift
//  VeilixTests
//

import UIKit
import XCTest
@testable import Veilix

final class ZipArchiveTests: XCTestCase {
    private func png(width: Int = 32, height: Int = 32) throws -> Data {
        try XCTUnwrap(TestImages.photo(width: width, height: height).pngData())
    }

    private func zip(_ contents: Data, name: String = "IMG_1234.png") throws -> Data {
        try XCTUnwrap(ZipArchive.makeStored(fileName: name, contents: contents))
    }

    private func fixtureData(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "zip"), name)
        return try Data(contentsOf: url)
    }

    func testRoundTrip() throws {
        let original = try png()
        XCTAssertEqual(ZipArchive.firstPNG(in: try zip(original)), original)
    }

    func testRecognizedAsArchive() throws {
        XCTAssertTrue(ZipArchive.isArchive(try zip(try png())))
        XCTAssertFalse(ZipArchive.isArchive(try png()))
        XCTAssertFalse(ZipArchive.isArchive(Data()))
    }

    /// The archive leaves the device, so it must not record when it was made.
    func testSameInputGivesIdenticalArchive() throws {
        let original = try png()
        XCTAssertEqual(try zip(original), try zip(original))
    }

    func testNonASCIINameIsAccepted() throws {
        let original = try png()
        XCTAssertEqual(ZipArchive.firstPNG(in: try zip(original, name: "картинка.png")), original)
    }

    // MARK: Archives made elsewhere

    /// Made with `zip -9`: compressed with DEFLATE.
    func testDeflatedArchiveFromCommandLineZip() async throws {
        let picked = try XCTUnwrap(PickedImage(data: try fixtureData("v4-aes-zip-cli")))
        XCTAssertEqual(picked.format, .png)
        let payload = try await SteganographyService.decode(from: picked.image, password: "пароль")
        XCTAssertEqual(payload.textValue, "v4 golden AES")
    }

    /// Made with `ditto`, like Finder's Compress: has a __MACOSX entry and sizes
    /// that appear only in the central directory.
    func testArchiveFromFinderCompress() async throws {
        let picked = try XCTUnwrap(PickedImage(data: try fixtureData("v4-aes-zip-ditto")))
        let payload = try await SteganographyService.decode(from: picked.image, password: "пароль")
        XCTAssertEqual(payload.textValue, "v4 golden AES")
    }

    // MARK: End to end

    func testPayloadSurvivesTheZip() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .text("через мессенджер"),
            into: TestImages.photo(),
            options: .testing(.aesGCM, password: "pw")
        )
        let archive = try zip(try XCTUnwrap(embedded.pngData()))

        let received = try XCTUnwrap(PickedImage(data: archive))
        XCTAssertEqual(received.format, .png)
        let payload = try await SteganographyService.decode(from: received.image, password: "pw")
        XCTAssertEqual(payload.textValue, "через мессенджер")
    }

    // MARK: Hostile or broken input

    func testEntryWithoutPNGIsIgnored() throws {
        XCTAssertNil(ZipArchive.firstPNG(in: try zip(Data("not an image".utf8), name: "fake.png")))
        XCTAssertNil(ZipArchive.firstPNG(in: try zip(try png(), name: "report.txt")))
    }

    func testChangedContentFailsTheChecksum() throws {
        let original = try png()
        var archive = try zip(original)
        // Inside the PNG data, past the local header and name.
        archive[archive.startIndex + 60] ^= 0xFF
        XCTAssertNil(ZipArchive.firstPNG(in: archive))
    }

    func testTruncatedArchive() throws {
        let archive = try zip(try png())
        for length in stride(from: 0, to: archive.count, by: 97) {
            XCTAssertNil(ZipArchive.firstPNG(in: Data(archive.prefix(length))), "\(length)")
        }
    }

    /// Random damage must only ever produce nil or the original, never a crash.
    func testRandomDamageNeverCrashes() throws {
        let original = try png(width: 8, height: 8)
        let archive = try zip(original)
        var rng = SplitMix64(seed: 99)
        for _ in 0..<3000 {
            var damaged = Array(archive)
            for _ in 0..<(1 + Int(rng.next() % 8)) {
                let target = Int(rng.next() % UInt64(damaged.count))
                damaged[target] = UInt8(truncatingIfNeeded: rng.next())
            }
            let result = ZipArchive.firstPNG(in: Data(damaged))
            XCTAssertTrue(result == nil || result == original)
        }
    }

    func testHeaderDamageAtEveryOffsetNeverCrashes() throws {
        let archive = try zip(try png(width: 8, height: 8))
        // The headers are at the very start and from the central directory on.
        let positions = Array(0..<42) + Array((archive.count - 90)..<archive.count)
        for position in positions {
            for value in [UInt8(0x00), 0x7F, 0xFF] {
                var damaged = Array(archive)
                damaged[position] = value
                _ = ZipArchive.firstPNG(in: Data(damaged))
            }
        }
    }

    func testNotAnArchive() {
        XCTAssertNil(ZipArchive.firstPNG(in: Data()))
        XCTAssertNil(ZipArchive.firstPNG(in: Data(repeating: 0, count: 500)))
        XCTAssertNil(PickedImage(data: Data([0x50, 0x4B, 0x03, 0x04, 0, 0, 0, 0])))
    }
}

final class ExportNameTests: XCTestCase {
    /// The name goes wherever the file goes.
    func testExportNamesDoNotMentionTheApp() {
        for _ in 0..<50 {
            for fileExtension in ["png", "zip"] {
                let name = TempExportStore.neutralFileName(extension: fileExtension)
                XCTAssertFalse(name.lowercased().contains("veilix"), name)
                XCTAssertTrue(name.hasPrefix("IMG_"), name)
                XCTAssertTrue(name.hasSuffix("." + fileExtension), name)
            }
        }
    }
}
