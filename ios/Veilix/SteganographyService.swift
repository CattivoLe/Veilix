//
//  SteganographyService.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import UIKit

enum StegoError: Error {
    case imageConversionFailed
    case messageTooLarge
    case decodingFailed
}

final class SteganographyService {

    static func encode(message: String, into image: UIImage) throws -> UIImage {

        guard var result = image.pixelData() else {
            throw StegoError.imageConversionFailed
        }

        var pixelData = result.data

        let messageData = message.data(using: .utf8) ?? Data()

        var length = UInt32(messageData.count)

        let lengthBytes = withUnsafeBytes(of: &length) {
            Data($0)
        }

        let fullData = lengthBytes + messageData

        let bits = fullData.flatMap { byte in
            (0..<8).reversed().map {
                (byte >> $0) & 1
            }
        }

        guard bits.count <= pixelData.count else {
            throw StegoError.messageTooLarge
        }

        for i in 0..<bits.count {
            pixelData[i] = (pixelData[i] & 0xFE) | bits[i]
        }

        guard let result = UIImage.from(
            pixelData: pixelData,
            width: result.width,
            height: result.height,
            scale: image.scale
        ) else {
            throw StegoError.imageConversionFailed
        }

        return result
    }

    static func decode(from image: UIImage) throws -> String {

        guard let result = image.pixelData() else {
            throw StegoError.imageConversionFailed
        }

        let pixelData = result.data

        var bytes: [UInt8] = []

        var currentByte: UInt8 = 0

        for (index, byte) in pixelData.enumerated() {

            currentByte = (currentByte << 1) | (byte & 1)

            if index % 8 == 7 {
                bytes.append(currentByte)
                currentByte = 0
            }
        }

        guard bytes.count >= 4 else {
            throw StegoError.decodingFailed
        }

        let lengthData = Data(bytes[0..<4])

        let messageLength = lengthData.withUnsafeBytes {
            $0.load(as: UInt32.self)
        }

        let start = 4
        let end = start + Int(messageLength)

        guard end <= bytes.count else {
            throw StegoError.decodingFailed
        }

        let messageData = Data(bytes[start..<end])

        guard let message = String(data: messageData, encoding: .utf8) else {
            throw StegoError.decodingFailed
        }

        return message
    }
}
