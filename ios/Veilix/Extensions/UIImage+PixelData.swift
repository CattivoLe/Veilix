//
//  UIImage+PixelData.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import UIKit

extension UIImage {
    /// Resizes the image so its longest edge fits `maxEdge` pixels and
    /// normalizes orientation to `.up`. Returns `self` untouched if already
    /// within bounds and oriented up. Used before stego embedding to keep
    /// the resulting PNG export at a reasonable file size.
    nonisolated func downscaledForStego(maxEdge: Int = Constants.maxEncodingPixelEdge) -> UIImage {
        guard let cg = cgImage else { return self }
        let pxLong = max(cg.width, cg.height)
        let needsResize = pxLong > maxEdge
        let needsRotation = imageOrientation != .up
        guard needsResize || needsRotation else { return self }

        let scale: CGFloat = needsResize ? CGFloat(maxEdge) / CGFloat(pxLong) : 1
        // `size` is in points and respects orientation, so this gives us the
        // correctly-oriented target size after EXIF rotation is applied.
        let target = CGSize(width: size.width * scale, height: size.height * scale)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1   // ensure pixel dimensions match `target` 1:1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    nonisolated func normalizedImage() -> UIImage {
        if imageOrientation == .up { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    nonisolated func pixelData() -> (data: [UInt8], width: Int, height: Int)? {
        guard let cgImage = normalizedImage().cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height

        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        let bitsPerComponent = 8

        var pixelData = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: bitsPerComponent,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (pixelData, width, height)
    }

    nonisolated static func from(pixelData: [UInt8], width: Int, height: Int, scale: CGFloat) -> UIImage? {
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        let bitsPerComponent = 8

        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let provider = CGDataProvider(
            data: Data(pixelData) as CFData
        ) else {
            return nil
        }

        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: bitsPerComponent,
            bitsPerPixel: bitsPerComponent * bytesPerPixel,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else {
            return nil
        }

        return UIImage(
            cgImage: cgImage,
            scale: scale,
            orientation: .up
        )
    }
}
