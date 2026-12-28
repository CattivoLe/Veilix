//
//  PickedImageTests.swift
//  VeilixTests
//
//  The diagnosis for images that went through a messenger depends on telling
//  file formats apart from their bytes.
//

import UIKit
import ImageIO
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

    // MARK: - Photos too large for the share extension

    private func encoded(_ type: String, width: Int, height: Int, options: [CFString: Any] = [:]) throws -> CGImageSource {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.8, green: 0.2, blue: 0.4, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), options as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return try XCTUnwrap(CGImageSourceCreateWithData(data, nil))
    }

    /// 24 MP is what recent iPhones shoot by default.
    func testLightThumbnailOfFullSizeIPhonePhotos() throws {
        for (type, format) in [("public.jpeg", ImageSourceFormat.jpeg), ("public.heic", .heif)] {
            let source = try encoded(type, width: 5712, height: 4284, options: [kCGImagePropertyOrientation: 6])
            let preview = try XCTUnwrap(
                ImagePreviewDecoder.lightThumbnail(of: source, format: format, maxEdge: 1024), type
            )
            XCTAssertEqual(preview.height, 1024, type)
            XCTAssertEqual(preview.width, 768, "Turned upright: \(type)")
        }
    }

    /// These would have to be held in memory whole.
    func testLightThumbnailSkipsExpensiveFormats() throws {
        let progressive = try encoded("public.jpeg", width: 600, height: 400, options: [
            kCGImagePropertyJFIFDictionary: [kCGImagePropertyJFIFIsProgressive: true],
        ])
        XCTAssertNil(ImagePreviewDecoder.lightThumbnail(of: progressive, format: .jpeg, maxEdge: 100))
        let gif = try encoded("com.compuserve.gif", width: 600, height: 400)
        XCTAssertNil(ImagePreviewDecoder.lightThumbnail(of: gif, format: .gif, maxEdge: 100))
    }
}
