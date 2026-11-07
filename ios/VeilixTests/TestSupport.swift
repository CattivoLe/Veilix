//
//  TestSupport.swift
//  VeilixTests
//

import UIKit
import XCTest
@testable import Veilix

enum TestImages {
    /// Noisy opaque image. Seeded, so it is the same on every run.
    static func photo(width: Int = 128, height: Int = 128) -> UIImage {
        var rng = SplitMix64(seed: 7)
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for i in 0..<(width * height) {
            for channel in 0..<3 {
                pixels[i * 4 + channel] = UInt8(truncatingIfNeeded: rng.next())
            }
        }
        return UIImage.from(pixelData: pixels, width: width, height: height, scale: 1)!
    }

    /// Image with the given alpha per pixel, loaded back from PNG bytes the way
    /// a transparent file arrives from disk.
    static func transparent(
        width: Int = 128,
        height: Int = 128,
        alpha: (Int, Int) -> UInt8
    ) -> UIImage {
        var rng = SplitMix64(seed: 9)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let a = alpha(x, y)
                let i = (y * width + x) * 4
                for channel in 0..<3 {
                    let value = Int(UInt8(truncatingIfNeeded: rng.next()))
                    pixels[i + channel] = UInt8(value * Int(a) / 255)
                }
                pixels[i + 3] = a
            }
        }
        let image = UIImage.from(pixelData: pixels, width: width, height: height, scale: 1)!
        return UIImage(data: image.pngData()!)!
    }

    /// What the recipient actually gets: the exported PNG read back from bytes.
    static func throughPNG(_ image: UIImage) -> UIImage {
        UIImage(data: image.pngData()!)!
    }

    static func fixture(_ name: String) throws -> UIImage {
        let bundle = Bundle(for: BundleToken.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: "png"),
            "Missing fixture \(name).png"
        )
        return try XCTUnwrap(UIImage(contentsOfFile: url.path))
    }

    private final class BundleToken {}
}

extension StegoOptions {
    static func testing(
        _ encryption: EncryptionAlgorithm,
        _ compression: CompressionAlgorithm = .zlib,
        password: String = ""
    ) -> StegoOptions {
        StegoOptions(
            encryption: encryption,
            compression: compression,
            password: password,
            maxImageEdge: nil
        )
    }
}

extension Payload {
    var textValue: String? {
        if case .text(let text) = self { return text }
        return nil
    }
}

/// Fails the test unless `body` throws the expected error.
func assertThrows(
    _ expected: StegoError,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ body: () async throws -> Void
) async {
    do {
        try await body()
        XCTFail("Expected \(expected), nothing was thrown", file: file, line: line)
    } catch let error as StegoError {
        XCTAssertEqual(
            error.localizedDescription,
            expected.localizedDescription,
            file: file,
            line: line
        )
    } catch {
        XCTFail("Expected \(expected), got \(error)", file: file, line: line)
    }
}
