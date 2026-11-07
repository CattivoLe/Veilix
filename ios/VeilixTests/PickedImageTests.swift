//
//  PickedImageTests.swift
//  VeilixTests
//
//  The diagnosis for images that went through a messenger depends on telling
//  file formats apart from their bytes.
//

import UIKit
import XCTest
@testable import Veilix

final class ImageSourceFormatTests: XCTestCase {
    private func format(of text: String, prefix: [UInt8] = []) -> ImageSourceFormat {
        ImageSourceFormat(sniffing: Data(prefix + Array(text.utf8)))
    }

    func testRealEncoderOutput() throws {
        let image = TestImages.photo(width: 16, height: 16)
        XCTAssertEqual(ImageSourceFormat(sniffing: try XCTUnwrap(image.pngData())), .png)
        XCTAssertEqual(ImageSourceFormat(sniffing: try XCTUnwrap(image.jpegData(compressionQuality: 0.8))), .jpeg)
    }

    func testGIF() {
        XCTAssertEqual(format(of: "GIF89a"), .gif)
    }

    func testWebPLossyAndLossless() {
        XCTAssertEqual(format(of: "RIFF\0\0\0\0WEBPVP8 "), .lossyWebP)
        XCTAssertEqual(format(of: "RIFF\0\0\0\0WEBPVP8L"), .unknown)
    }

    func testHEIF() {
        XCTAssertEqual(format(of: "ftypheic", prefix: [0, 0, 0, 24]), .heif)
        XCTAssertEqual(format(of: "ftypmif1", prefix: [0, 0, 0, 24]), .heif)
    }

    func testShortOrUnfamiliarData() {
        XCTAssertEqual(ImageSourceFormat(sniffing: Data()), .unknown)
        XCTAssertEqual(ImageSourceFormat(sniffing: Data([0x89, 0x50])), .unknown)
        XCTAssertEqual(format(of: "BM............"), .unknown)
    }

    func testWhichFormatsCanCarryData() {
        for format in [ImageSourceFormat.png, .unknown] {
            XCTAssertTrue(format.canCarryData, "\(format)")
        }
        for format in [ImageSourceFormat.jpeg, .heif, .lossyWebP, .gif, .camera] {
            XCTAssertFalse(format.canCarryData, "\(format)")
        }
    }

    func testOnlyLossyFormatsAreNamedInTheNotice() {
        XCTAssertEqual(ImageSourceFormat.jpeg.lossyName, "JPEG")
        XCTAssertNil(ImageSourceFormat.png.lossyName)
        // Just taken, so nothing was lost and there is nothing to explain.
        XCTAssertNil(ImageSourceFormat.camera.lossyName)
    }
}

final class PickedImageTests: XCTestCase {
    func testPixelCountComesFromTheHeader() throws {
        let data = try XCTUnwrap(TestImages.photo(width: 20, height: 10).pngData())
        XCTAssertEqual(PickedImage.pixelCount(of: data), 200)
    }

    func testNotAnImage() {
        XCTAssertNil(PickedImage(data: Data("not an image".utf8)))
        XCTAssertNil(PickedImage.pixelCount(of: Data("not an image".utf8)))
    }

    /// The scenario the notice exists for: an image goes through a messenger as
    /// a photo. The payload must be gone, and the format must be what says so.
    func testRecompressionDestroysPayloadAndIsDiagnosed() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .text("secret"),
            into: TestImages.photo(),
            options: .testing(.aesGCM, password: "pw")
        )
        let sent = try XCTUnwrap(embedded.jpegData(compressionQuality: 0.9))

        let received = try XCTUnwrap(PickedImage(data: sent))
        XCTAssertEqual(received.format, .jpeg)
        XCTAssertFalse(received.format.canCarryData)

        await assertThrows(.wrongPasswordOrCorrupted) {
            _ = try await SteganographyService.decode(from: received.image, password: "pw")
        }
    }

    func testExportedPNGStillOpens() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .text("secret"),
            into: TestImages.photo(),
            options: .testing(.aesGCM, password: "pw")
        )
        let received = try XCTUnwrap(PickedImage(data: try XCTUnwrap(embedded.pngData())))
        XCTAssertEqual(received.format, .png)

        let payload = try await SteganographyService.decode(from: received.image, password: "pw")
        XCTAssertEqual(payload.textValue, "secret")
    }
}
