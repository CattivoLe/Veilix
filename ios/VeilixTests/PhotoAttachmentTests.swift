//
//  PhotoAttachmentTests.swift
//  VeilixTests
//
//  Compressing a gallery photo for hiding, fitting it into a carrier, and
//  previewing an image that comes out of one.
//

import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Veilix

final class PhotoAttachmentTests: XCTestCase {

    // MARK: - Fixtures

    /// Smooth gradient, so JPEG sizes behave like a photo's.
    private func gradient(width: Int, height: Int, alpha: UInt8 = 255) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let colors = [
            CGColor(srgbRed: 0.9, green: 0.2, blue: 0.1, alpha: CGFloat(alpha) / 255),
            CGColor(srgbRed: 0.1, green: 0.3, blue: 0.9, alpha: CGFloat(alpha) / 255),
        ] as CFArray
        let fill = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1])!
        context.drawLinearGradient(
            fill,
            start: .zero,
            end: CGPoint(x: width, y: height),
            options: []
        )
        return context.makeImage()!
    }

    private func encode(_ image: CGImage, as type: UTType, properties: [CFString: Any] = [:]) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A camera-style JPEG: stored landscape, displayed portrait (orientation
    /// 6), with location, date, device and IPTC metadata.
    private func cameraJPEG(width: Int = 1500, height: Int = 1000) -> Data {
        encode(gradient(width: width, height: height), as: .jpeg, properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 44.8125,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 20.4612,
                kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:01 10:00:00",
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Apple",
                kCGImagePropertyTIFFModel: "iPhone 16 Pro",
            ],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCCity: "Belgrade",
            ],
        ])
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func size(of data: Data) throws -> (width: Int, height: Int) {
        let props = try properties(of: data)
        return (
            try XCTUnwrap(props[kCGImagePropertyPixelWidth] as? Int),
            try XCTUnwrap(props[kCGImagePropertyPixelHeight] as? Int)
        )
    }

    // MARK: - Compression (AC-4)

    func testResultIsJPEGWithoutMetadataAndUpright() throws {
        let source = cameraJPEG()
        // The fixture really carries what has to go away.
        let sourceProps = try properties(of: source)
        XCTAssertNotNil(sourceProps[kCGImagePropertyGPSDictionary])
        XCTAssertEqual(sourceProps[kCGImagePropertyOrientation] as? Int, 6)

        let result = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 1024, quality: 70))

        XCTAssertEqual(Array(result.prefix(3)), [0xFF, 0xD8, 0xFF])
        XCTAssertEqual(ImageSourceFormat(sniffing: result), .jpeg)

        let (width, height) = try size(of: result)
        XCTAssertEqual(max(width, height), 1024)
        XCTAssertLessThan(width, height, "Orientation must be applied to the pixels")

        let props = try properties(of: result)
        XCTAssertNil(props[kCGImagePropertyGPSDictionary])
        XCTAssertNil(props[kCGImagePropertyIPTCDictionary])
        XCTAssertNil((props[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal])
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFMake])
        XCTAssertNil(tiff?[kCGImagePropertyTIFFModel])
        let orientation = props[kCGImagePropertyOrientation] as? Int
        XCTAssertTrue(orientation == nil || orientation == 1)
    }

    func testSmallPhotoIsNotUpscaled() throws {
        let source = encode(gradient(width: 500, height: 300), as: .png)
        let result = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 2048, quality: 70))
        let (width, height) = try size(of: result)
        XCTAssertEqual(width, 500)
        XCTAssertEqual(height, 300)
    }

    func testTransparencyBecomesWhite() throws {
        let source = encode(gradient(width: 64, height: 64, alpha: 0), as: .png)
        let result = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 640, quality: 90))
        let image = try XCTUnwrap(UIImage(data: result))
        let pixels = try XCTUnwrap(image.pixelData()).data
        XCTAssertGreaterThan(pixels[0], 245)
        XCTAssertGreaterThan(pixels[1], 245)
        XCTAssertGreaterThan(pixels[2], 245)
    }

    func testLowerQualityIsSmaller() throws {
        let source = cameraJPEG()
        let high = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 1024, quality: 95))
        let low = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 1024, quality: 30))
        XCTAssertLessThan(low.count, high.count)
    }

    func testUnreadableSourceThrows() {
        XCTAssertThrowsError(try PhotoAttachmentCompressor.compress(Data("not an image".utf8), settings: .default)) {
            XCTAssertEqual($0 as? PhotoAttachmentCompressor.Failure, .unreadableSource)
        }
    }

    // MARK: - Settings (AC-8)

    func testStoredSettingsFallBackToDefaults() {
        XCTAssertEqual(PhotoCompressionSettings(storedEdge: 1600, storedQuality: 55), .init(maxEdge: 1600, quality: 55))
        XCTAssertEqual(PhotoCompressionSettings(storedEdge: 999, storedQuality: 55).maxEdge, 1024)
        XCTAssertEqual(PhotoCompressionSettings(storedEdge: 640, storedQuality: 57).quality, 70)
        XCTAssertEqual(PhotoCompressionSettings(storedEdge: 640, storedQuality: 100).quality, 70)
        XCTAssertEqual(PhotoCompressionSettings(storedEdge: 0, storedQuality: 0), .default)
    }

    func testOverheadMatchesTheEnvelope() {
        let envelope = PayloadEnvelope.encode(.file(name: PhotoAttachmentCompressor.fileName, data: Data()))
        XCTAssertEqual(PhotoAttachmentCompressor.overhead(requiresPassword: false), envelope.count)
        XCTAssertEqual(PhotoAttachmentCompressor.overhead(requiresPassword: true), envelope.count + 16)
    }

    // MARK: - Fit (AC-6)

    /// Size grows with both edge and quality, like a real encoder.
    private func fakeEncode(_ source: Data, _ settings: PhotoCompressionSettings) -> Data {
        Data(count: settings.maxEdge * settings.quality)
    }

    func testFitKeepsCurrentSettingsWhenTheyFit() {
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 1024, quality: 70),
            preferredLimit: nil, limit: 1_000_000, encode: fakeEncode
        )
        XCTAssertEqual(fit?.settings, .init(maxEdge: 1024, quality: 70))
    }

    func testFitPicksHighestQualityOnLargestFittingPreset() {
        // 1024 × 50 = 51 200 fits 52 000; 1024 × 55 doesn't.
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 1024, quality: 90),
            preferredLimit: nil, limit: 52_000, encode: fakeEncode
        )
        XCTAssertEqual(fit?.settings, .init(maxEdge: 1024, quality: 50))
        XCTAssertLessThanOrEqual(fit?.data.count ?? .max, 52_000)
    }

    func testFitStepsDownThePresets() {
        // 1024 × 30 = 30 720 is too much, 640 × 45 = 28 800 fits.
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 2048, quality: 70),
            preferredLimit: nil, limit: 30_000, encode: fakeEncode
        )
        XCTAssertEqual(fit?.settings, .init(maxEdge: 640, quality: 45))
    }

    func testFitNeverRaisesQuality() {
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 640, quality: 40),
            preferredLimit: nil, limit: 1_000_000, encode: fakeEncode
        )
        XCTAssertEqual(fit?.settings, .init(maxEdge: 640, quality: 40))
    }

    func testFitPrefersTheStealthTargetWhenReachable() {
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 2048, quality: 95),
            preferredLimit: 40_000, limit: 1_000_000, encode: fakeEncode
        )
        XCTAssertLessThanOrEqual(fit?.data.count ?? .max, 40_000)
    }

    func testFitFallsBackToTheLimitWhenTheTargetIsOutOfReach() {
        // The minimum (640 × 30 = 19 200) is above the preferred 10 000.
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .init(maxEdge: 1024, quality: 70),
            preferredLimit: 10_000, limit: 1_000_000, encode: fakeEncode
        )
        XCTAssertEqual(fit?.settings, .init(maxEdge: 1024, quality: 70))
    }

    func testFitFailsWhenNothingFits() {
        let fit = PhotoAttachmentCompressor.fit(
            Data(), from: .default,
            preferredLimit: nil, limit: 19_199, encode: fakeEncode
        )
        XCTAssertNil(fit)
    }

    func testFitWithTheRealEncoderStaysWithinTheLimit() throws {
        let source = cameraJPEG()
        let large = try PhotoAttachmentCompressor.compress(source, settings: .init(maxEdge: 2048, quality: 95))
        let limit = large.count / 4
        let fit = try XCTUnwrap(PhotoAttachmentCompressor.fit(
            source, from: .init(maxEdge: 2048, quality: 95), preferredLimit: nil, limit: limit
        ))
        XCTAssertLessThanOrEqual(fit.data.count, limit)
        XCTAssertEqual(fit.data, try PhotoAttachmentCompressor.compress(source, settings: fit.settings))
    }

    // MARK: - Preview (AC-10, AC-11)

    func testPreviewIsDecidedBySignature() {
        let jpeg = encode(gradient(width: 32, height: 32), as: .jpeg)
        let png = encode(gradient(width: 32, height: 32), as: .png)
        XCTAssertTrue(ImagePreviewDecoder.isPreviewableFormat(jpeg))
        XCTAssertTrue(ImagePreviewDecoder.isPreviewableFormat(png))
        XCTAssertTrue(ImagePreviewDecoder.isPreviewableFormat(Data("RIFF\0\0\0\0WEBPVP8L".utf8)))
        XCTAssertFalse(ImagePreviewDecoder.isPreviewableFormat(Data("%PDF-1.7\n".utf8)))
        XCTAssertFalse(ImagePreviewDecoder.isPreviewableFormat(Data("GIF89a".utf8)))
        XCTAssertFalse(ImagePreviewDecoder.isPreviewableFormat(Data()))
        XCTAssertFalse(ImagePreviewDecoder.isPreviewableFormat(Data([0xFF, 0xD8])))
    }

    func testPreviewIsDownscaled() throws {
        let jpeg = encode(gradient(width: 3000, height: 1500), as: .jpeg)
        let preview = try XCTUnwrap(ImagePreviewDecoder.thumbnail(of: jpeg, maxEdge: ImagePreviewDecoder.extensionMaxEdge))
        XCTAssertEqual(max(preview.width, preview.height), 1024)
    }

    func testPreviewRespectsOrientation() throws {
        let preview = try XCTUnwrap(ImagePreviewDecoder.thumbnail(of: cameraJPEG(), maxEdge: 512))
        XCTAssertLessThan(preview.width, preview.height)
    }

    func testOversizedHeaderGetsNoPreview() {
        XCTAssertNil(ImagePreviewDecoder.thumbnail(of: pngHeader(width: 20_000, height: 20_000), maxEdge: 1024))
    }

    func testBrokenImagesGetNoPreview() {
        let jpeg = encode(gradient(width: 64, height: 64), as: .jpeg)
        XCTAssertNil(ImagePreviewDecoder.thumbnail(of: jpeg.prefix(20), maxEdge: 1024))
        XCTAssertNil(ImagePreviewDecoder.thumbnail(of: Data("%PDF-1.7\n".utf8), maxEdge: 1024))
    }

    /// PNG with a valid IHDR claiming the given size and no pixel data.
    private func pngHeader(width: UInt32, height: UInt32) -> Data {
        func bigEndian(_ value: UInt32) -> Data {
            withUnsafeBytes(of: value.bigEndian) { Data($0) }
        }
        func chunk(_ type: String, _ body: Data) -> Data {
            let typed = Data(type.utf8) + body
            return bigEndian(UInt32(body.count)) + typed + bigEndian(CRC32.checksum(typed))
        }
        var ihdr = bigEndian(width) + bigEndian(height)
        ihdr.append(contentsOf: [8, 2, 0, 0, 0])
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
            + chunk("IHDR", ihdr)
            + chunk("IEND", Data())
    }

    // MARK: - Full cycle (AC-9)

    func testCompressedPhotoSurvivesEmbedding() async throws {
        let photo = try PhotoAttachmentCompressor.compress(cameraJPEG(width: 800, height: 600), settings: .minimum)
        let carrier = TestImages.photo(width: 512, height: 512)

        let embedded = try await SteganographyService.encode(
            payload: .file(name: PhotoAttachmentCompressor.fileName, data: photo),
            into: carrier,
            options: .testing(.aesGCM, .none, password: "pw")
        )
        let decoded = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: "pw"
        )

        guard case .file(let name, let data) = decoded else {
            return XCTFail("Expected a file, got \(decoded)")
        }
        XCTAssertEqual(name, "photo.jpg")
        XCTAssertEqual(data, photo)
        XCTAssertNotNil(ImagePreviewDecoder.thumbnail(of: data, maxEdge: ImagePreviewDecoder.appMaxEdge))
    }
}
