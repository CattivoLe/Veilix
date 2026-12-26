//
//  PhotoCleanerTests.swift
//  VeilixTests
//
//  "Clean a photo": metadata goes, the picture stays exactly as it was.
//

import CoreImage
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Veilix

final class PhotoCleanerTests: XCTestCase {

    // MARK: - Fixtures

    private func picture(
        width: Int = 600,
        height: Int = 400,
        space: CFString = CGColorSpace.sRGB,
        alpha: Bool = false
    ) -> CGImage {
        let colorSpace = CGColorSpace(name: space)!
        let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: (alpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue
        )!
        let gradient = CGGradient(
            colorSpace: colorSpace,
            colorComponents: [1, 0.1, 0, 1, 0, 0.2, 1, alpha ? 0.2 : 1],
            locations: [0, 1], count: 2
        )!
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
        return context.makeImage()!
    }

    /// Everything a camera and an editor leave in a file.
    private func photo(_ image: CGImage, as type: UTType, orientation: Int = 1) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyOrientation: orientation,
            kCGImageDestinationEmbedThumbnail: true,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 44.8125, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 20.4612, kCGImagePropertyGPSLongitudeRef: "W",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:01 10:00:00",
                kCGImagePropertyExifFNumber: 1.8,
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone 16 Pro",
                kCGImagePropertyTIFFSoftware: "SecretEditor", kCGImagePropertyTIFFArtist: "Jane Secret",
            ],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCCity: "Belgrade", kCGImagePropertyIPTCCaptionAbstract: "Secret caption",
            ],
        ] as [CFString: Any] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func source(_ data: Data) throws -> CGImageSource {
        try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    }

    private func pixels(_ data: Data) throws -> [UInt8] {
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(try source(data), 0, nil))
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.displayP3)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return bytes
    }

    /// The whole promise in one place. Checks the result with ImageIO and by
    /// looking for the texts in the raw bytes, not with the cleaner's own check.
    @discardableResult
    private func assertCleans(
        _ data: Data,
        reencodes: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> PhotoCleaner.Result {
        let result = try PhotoCleaner.clean(data)
        XCTAssertEqual(result.isReencoded, reencodes, file: file, line: line)

        let properties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(try source(result.data), 0, nil) as? [CFString: Any]
        )
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary], file: file, line: line)
        XCTAssertNil(properties[kCGImagePropertyIPTCDictionary], file: file, line: line)
        XCTAssertNil(properties[kCGImagePropertyMakerAppleDictionary], file: file, line: line)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifDateTimeOriginal], file: file, line: line)
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFModel], file: file, line: line)
        for text in ["iPhone", "Secret", "Belgrade", "2026:12:01", "ns.adobe.com", "Photoshop"] {
            XCTAssertNil(result.data.range(of: Data(text.utf8)), "\(text) is still there", file: file, line: line)
        }
        XCTAssertEqual(PhotoFindings.leftovers(in: try source(result.data)), [], file: file, line: line)
        XCTAssertTrue(try PhotoCleaner.inspect(result.data).isEmpty, file: file, line: line)

        XCTAssertEqual(
            try PhotoCleaner.Traits(source(result.data)), try PhotoCleaner.Traits(source(data)),
            "Size, orientation, color profile and transparency stay", file: file, line: line
        )
        if !reencodes {
            XCTAssertEqual(try pixels(result.data), try pixels(data), "The picture is untouched", file: file, line: line)
        }
        return result
    }

    // MARK: - What's found

    func testFindingsAreInPlainTerms() throws {
        let findings = try PhotoCleaner.inspect(photo(picture(), as: .jpeg))
        XCTAssertTrue(findings.hasLocation)
        XCTAssertEqual(findings.coordinate?.latitude ?? 0, 44.8125, accuracy: 0.001)
        XCTAssertEqual(findings.coordinate?.longitude ?? 0, -20.4612, accuracy: 0.001, "West is negative")
        XCTAssertEqual(findings.placeName, "Belgrade")
        XCTAssertNotNil(findings.date)
        XCTAssertEqual(findings.device, "Apple iPhone 16 Pro")
        XCTAssertEqual(findings.other, [.author, .caption, .software, .technical])
    }

    func testPlainPictureHasNoFindings() throws {
        let png = try XCTUnwrap(UIImage(cgImage: picture()).pngData())
        let findings = try PhotoCleaner.inspect(png)
        XCTAssertTrue(findings.isEmpty, "\(findings)")
    }

    // MARK: - Formats

    func testJPEGWithLocation() throws {
        let result = try assertCleans(photo(picture(), as: .jpeg))
        XCTAssertEqual(result.fileExtension, "jpg")
    }

    func testRotatedPhotosStayRotated() throws {
        for orientation in 1...8 {
            for type in [UTType.jpeg, .heic, .png] {
                let result = try assertCleans(photo(picture(), as: type, orientation: orientation))
                let kept = try PhotoCleaner.Traits(source(result.data)).orientation
                XCTAssertEqual(kept, orientation, "\(type.identifier)")
                // What the recipient sees: turned the same way.
                let image = try XCTUnwrap(UIImage(data: result.data))
                XCTAssertEqual(image.size.width < image.size.height, orientation >= 5)
            }
        }
    }

    func testHEIC() throws {
        // Larger than a tile, so the file is a grid like a camera's.
        let result = try assertCleans(photo(picture(width: 1600, height: 1200, space: CGColorSpace.displayP3), as: .heic))
        XCTAssertEqual(result.fileExtension, "heic")
    }

    func testPNG() throws {
        let result = try assertCleans(photo(picture(), as: .png))
        XCTAssertEqual(result.fileExtension, "png")
    }

    func testTransparencyStays() throws {
        try assertCleans(photo(picture(alpha: true), as: .png))
        try assertCleans(photo(picture(alpha: true), as: .heic))
    }

    func testWideColorStays() throws {
        for type in [UTType.jpeg, .heic, .png] {
            let result = try assertCleans(photo(picture(space: CGColorSpace.displayP3), as: type))
            XCTAssertEqual(try PhotoCleaner.Traits(source(result.data)).colorSpace, "Display P3")
        }
        let adobe = try assertCleans(photo(picture(space: CGColorSpace.adobeRGB1998), as: .jpeg))
        XCTAssertEqual(try PhotoCleaner.Traits(source(adobe.data)).colorSpace, "Adobe RGB (1998)")
    }

    func testOtherFormatIsReencodedAndSaysSo() throws {
        let result = try assertCleans(
            photo(picture(space: CGColorSpace.displayP3), as: .tiff, orientation: 6), reencodes: true
        )
        XCTAssertEqual(result.fileExtension, "png")
    }

    func testLosslessWebP() throws {
        // A 16 × 16 picture with an extended header and a made-up EXIF chunk.
        let plain = try XCTUnwrap(Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA=="))
        let picture = plain.dropFirst(12)
        let traits = try PhotoCleaner.Traits(source(plain))
        var body = Data("WEBPVP8X".utf8) + Data([10, 0, 0, 0, 0x08, 0, 0, 0])
        body += Data([UInt8(traits.width - 1), 0, 0, UInt8(traits.height - 1), 0, 0])
        body += picture
        body += Data("EXIF".utf8) + Data([6, 0, 0, 0]) + Data("Secret".utf8)
        let data = Data("RIFF".utf8) + Data([UInt8(body.count), 0, 0, 0]) + body

        let output = try MetadataStripper.strip(data, orientation: 1)
        XCTAssertTrue(output.removedAnything)
        XCTAssertNil(output.data.range(of: Data("Secret".utf8)))
        XCTAssertEqual(try PhotoCleaner.Traits(source(output.data)), traits)
    }

    func testAnimatedGIFKeepsItsFrames() throws {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, 2, nil))
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        for alpha in [false, true] {
            CGImageDestinationAddImage(destination, picture(width: 64, height: 48, alpha: alpha), [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2],
            ] as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        var gif = data as Data
        gif.removeLast() // the end mark
        gif += Data([0x21, 0xFE, 6]) + Data("Secret".utf8) + Data([0, 0x3B])

        let result = try assertCleans(gif)
        XCTAssertEqual(result.fileExtension, "gif")
        XCTAssertEqual(CGImageSourceGetCount(try source(result.data)), 2)
        let file = CGImageSourceCopyProperties(try source(result.data), nil) as? [CFString: Any]
        XCTAssertNotNil((file?[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFLoopCount])
    }

    // MARK: - Things hidden outside the usual fields

    func testDataAfterThePictureIsCut() throws {
        let photo = try photo(picture(), as: .jpeg)
        try assertCleans(photo + Data("ftypmp42 Secret video of a motion photo".utf8))
        try assertCleans(self.photo(picture(), as: .png) + Data("Secret".utf8))
    }

    func testCommentsAndTextChunksAreCut() throws {
        var jpeg = try photo(picture(), as: .jpeg)
        jpeg.insert(contentsOf: [0xFF, 0xFE, 0x00, 0x08] + Array("Secret".utf8), at: 2)
        try assertCleans(jpeg)

        var png = try photo(picture(), as: .png)
        let chunk = Data("tEXtComment\0Secret".utf8)
        var record = Data()
        record.appendUInt(chunk.count - 4, bytes: 4)
        record += chunk
        record.appendUInt(Int(CRC32.checksum(chunk)), bytes: 4)
        png.insert(contentsOf: record, at: 33) // after IHDR
        try assertCleans(png)
    }

    func testEmbeddedThumbnailIsCut() throws {
        let data = try photo(picture(width: 1600, height: 1200), as: .jpeg)
        XCTAssertGreaterThan(jpegCount(in: data), 1, "The fixture must have a thumbnail")
        XCTAssertEqual(jpegCount(in: try assertCleans(data).data), 1)
    }

    private func jpegCount(in data: Data) -> Int {
        var count = 0
        var range = data.startIndex..<data.endIndex
        while let hit = data.range(of: Data([0xFF, 0xD8, 0xFF]), in: range) {
            count += 1
            range = hit.upperBound..<data.endIndex
        }
        return count
    }

    func testHDRStaysInHEICAndIsReportedForJPEG() throws {
        guard #available(iOS 18, *) else { throw XCTSkip("Writes a gain map") }
        let base = CIImage(cgImage: picture(space: CGColorSpace.displayP3))
        let hdr = base.applyingFilter("CIExposureAdjust", parameters: ["inputEV": 1.5])
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let context = CIContext()

        let heic = try XCTUnwrap(context.heifRepresentation(
            of: base, format: .RGBA8, colorSpace: space, options: [.hdrImage: hdr]
        ))
        try XCTSkipIf(PhotoFindings.auxiliaryTypes(in: source(heic)).isEmpty, "No gain map written here")
        let cleanHEIC = try PhotoCleaner.clean(heic)
        XCTAssertFalse(cleanHEIC.lostHDR)
        XCTAssertFalse(cleanHEIC.isReencoded)

        let jpeg = try XCTUnwrap(context.jpegRepresentation(of: base, colorSpace: space, options: [.hdrImage: hdr]))
        XCTAssertTrue(try PhotoCleaner.clean(jpeg).lostHDR)
    }

    // MARK: - Veilix's own images

    func testHiddenMessageInPNGSurvives() async throws {
        let embedded = try await SteganographyService.encode(
            payload: .text("still here"),
            into: TestImages.photo(width: 256, height: 256),
            options: .testing(.aesGCM, password: "pw")
        )
        let clean = try PhotoCleaner.clean(XCTUnwrap(embedded.pngData()))
        let decoded = try await SteganographyService.decode(from: XCTUnwrap(UIImage(data: clean.data)), password: "pw")
        XCTAssertEqual(decoded.textValue, "still here")
    }

    // MARK: - Failures

    func testUnreadableAndBrokenFiles() throws {
        XCTAssertThrowsError(try PhotoCleaner.clean(Data("not a photo".utf8)))
        XCTAssertThrowsError(try PhotoCleaner.clean(Data()))
        // Cut in half and with damaged tables: an error or a clean file, no crash.
        for type in [UTType.jpeg, .heic, .png] {
            let data = try photo(picture(), as: type)
            for step in stride(from: 0, to: min(data.count, 3000), by: 7) {
                var broken = data
                broken[step] ^= 0xFF
                _ = try? MetadataStripper.strip(broken, orientation: 6)
                _ = try? MetadataStripper.strip(data.prefix(step), orientation: 6)
            }
        }
    }

    func testReencodingRespectsTheMemoryLimit() throws {
        let tiff = try photo(picture(), as: .tiff)
        XCTAssertThrowsError(try PhotoCleaner.clean(tiff, pixelLimit: 1000)) {
            XCTAssertEqual($0 as? PhotoCleaner.Failure, .tooLarge)
        }
        // Cutting metadata out needs no decoding, so the size doesn't matter.
        XCTAssertNoThrow(try PhotoCleaner.clean(photo(picture(), as: .heic), pixelLimit: 1000))
    }

    func testMetadataIsNeverCalledClean() throws {
        let data = try photo(picture(), as: .jpeg)
        let traits = try PhotoCleaner.Traits(source(data))
        XCTAssertFalse(PhotoCleaner.isClean(data, matching: traits, pixelLimit: .max))
    }

    // MARK: - Screen model

    @MainActor
    func testModelCleansSeveralFilesAndLeavesOriginalsAlone() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = try photo(picture(), as: .jpeg)
        let second = try photo(picture(), as: .heic, orientation: 6)
        let urls = ["2026-12-01 Belgrade.jpg", "second.heic", "broken.jpg"].map(folder.appendingPathComponent)
        try first.write(to: urls[0])
        try second.write(to: urls[1])
        try Data("nope".utf8).write(to: urls[2])

        let model = PhotoCleanupModel(limits: .app)
        model.load(urls)
        try await wait(for: .review, in: model)
        XCTAssertEqual(model.photos.count, 3)
        XCTAssertEqual(model.failures, [.unreadable])
        XCTAssertTrue(model.photos[0].findings.hasLocation)
        XCTAssertNotNil(model.photos[0].thumbnail)

        model.clean()
        try await wait(for: .done, in: model)
        let results = model.cleanURLs
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(Set(results.map(\.lastPathComponent)).count, 2)
        for url in results {
            XCTAssertNotNil(url.lastPathComponent.range(of: #"^IMG_\d{4}\.(jpg|heic)$"#, options: .regularExpression))
            XCTAssertTrue(try PhotoCleaner.inspect(Data(contentsOf: url)).isEmpty)
        }
        XCTAssertEqual(try Data(contentsOf: urls[0]), first)
        XCTAssertEqual(try Data(contentsOf: urls[1]), second)

        model.reset()
        XCTAssertEqual(model.phase, .empty)
        XCTAssertFalse(results.contains { FileManager.default.fileExists(atPath: $0.path) }, "Nothing is left behind")
    }

    /// Photos offers a JPEG it would re-encode ahead of the original HEIC.
    func testOriginalHEICIsPreferredOverConvertedJPEG() {
        XCTAssertEqual(
            PhotoCleanupFiles.imageTypes(offered: ["public.jpeg", "public.heic"]),
            ["public.heic", "public.jpeg"]
        )
        XCTAssertEqual(
            PhotoCleanupFiles.imageTypes(offered: ["public.url", "public.png", "public.jpeg"]),
            ["public.png", "public.jpeg"]
        )
    }

    @MainActor
    private func wait(for phase: PhotoCleanupModel.Phase, in model: PhotoCleanupModel) async throws {
        for _ in 0..<400 where model.phase != phase {
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertEqual(model.phase, phase)
    }
}
