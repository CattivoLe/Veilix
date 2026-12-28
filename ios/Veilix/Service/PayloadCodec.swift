//
//  PayloadCodec.swift
//  Veilix
//
//  Container layout (43 bytes, stored sequentially in the first 344 RGB-channel
//  LSBs of the image — alpha channel is skipped):
//
//    +-------------------+--------+
//    | Magic "VLX1"      | 4 B    |
//    | Version           | 1 B    |
//    | Encryption algo   | 1 B    |
//    | Compression algo  | 1 B    |
//    | Salt              | 16 B   |
//    | Nonce             | 12 B   |
//    | Body length (BE)  | 4 B    |
//    | Header CRC32 (BE) | 4 B    |
//    +-------------------+--------+
//

import Foundation

nonisolated struct PayloadHeader: Sendable {
    static let magic: [UInt8] = [0x56, 0x4C, 0x58, 0x31] // "VLX1"
    /// Version written for this marked format, which new images now use only
    /// when there is no password. Password-protected images use v4, which has
    /// no such header at all — see `StealthFormat`.
    ///   v1 — HKDF-derived keys, raw UTF-8 text body
    ///   v2 — PBKDF2-derived keys, raw UTF-8 text body
    ///   v3 — PBKDF2-derived keys, PayloadEnvelope body (supports files)
    /// Decoder still reads all three.
    static let currentVersion: UInt8 = 3
    static let supportedVersions: Set<UInt8> = [1, 2, 3]
    static let size: Int = 43
    static let bitSize: Int = size * 8

    var version: UInt8
    var encryption: EncryptionAlgorithm
    var compression: CompressionAlgorithm
    var salt: Data       // 16 bytes
    var nonce: Data      // 12 bytes
    var bodyLength: UInt32
}

nonisolated enum PayloadCodec {
    static func encode(_ header: PayloadHeader) -> Data {
        var data = Data(capacity: PayloadHeader.size)
        data.append(contentsOf: PayloadHeader.magic)
        data.append(header.version)
        data.append(header.encryption.rawValue)
        data.append(header.compression.rawValue)
        data.append(header.salt)
        data.append(header.nonce)
        data.append(contentsOf: uint32BigEndian(header.bodyLength))

        let crc = CRC32.checksum(data)
        data.append(contentsOf: uint32BigEndian(crc))
        return data
    }

    static func decode(_ data: Data) throws -> PayloadHeader {
        guard data.count == PayloadHeader.size else {
            throw StegoError.headerCorrupted
        }

        let bytes = Array(data)

        guard Array(bytes[0..<4]) == PayloadHeader.magic else {
            throw StegoError.noHiddenData
        }

        let storedCRC = readUInt32BigEndian(bytes, at: 39)
        let computedCRC = CRC32.checksum(Data(bytes[0..<39]))
        guard storedCRC == computedCRC else {
            throw StegoError.headerCorrupted
        }

        let version = bytes[4]
        guard PayloadHeader.supportedVersions.contains(version) else {
            throw StegoError.unsupportedVersion(version)
        }

        guard
            let enc = EncryptionAlgorithm(rawValue: bytes[5]),
            let comp = CompressionAlgorithm(rawValue: bytes[6])
        else {
            throw StegoError.unsupportedAlgorithm
        }

        let salt = Data(bytes[7..<23])
        let nonce = Data(bytes[23..<35])
        let bodyLen = readUInt32BigEndian(bytes, at: 35)

        return PayloadHeader(
            version: version,
            encryption: enc,
            compression: comp,
            salt: salt,
            nonce: nonce,
            bodyLength: bodyLen
        )
    }

    static func hasMagic(_ bytes: ArraySlice<UInt8>) -> Bool {
        guard bytes.count >= 4 else { return false }
        let start = bytes.startIndex
        return bytes[start] == PayloadHeader.magic[0]
            && bytes[start + 1] == PayloadHeader.magic[1]
            && bytes[start + 2] == PayloadHeader.magic[2]
            && bytes[start + 3] == PayloadHeader.magic[3]
    }

    // MARK: - Helpers

    private static func uint32BigEndian(_ value: UInt32) -> [UInt8] {
        [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
    }

    private static func readUInt32BigEndian(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }
}
