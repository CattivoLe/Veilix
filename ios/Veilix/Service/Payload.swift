//
//  Payload.swift
//  Veilix
//
//  Higher-level payload model and on-disk envelope. Veilix v3 wraps the
//  message bytes in a thin envelope so we can carry text and files using the
//  same encoder. Earlier versions (v1/v2) stored raw UTF-8 text directly; the
//  decoder maps those to `.text(...)` for backwards-compat.
//

import Foundation

nonisolated enum Payload: Sendable {
    case text(String)
    case file(name: String, data: Data)

    /// Bytes the user-visible payload occupies BEFORE compression+encryption.
    /// Used by the capacity indicator.
    var rawByteCount: Int {
        switch self {
        case .text(let s):       return s.utf8.count
        case .file(_, let data): return data.count
        }
    }

    var isFile: Bool {
        if case .file = self { return true }
        return false
    }
}

/// Wire format for the inner payload (placed inside the compressed/encrypted
/// body). Type byte + optional name length + data bytes.
nonisolated enum PayloadEnvelope {
    static let textKind: UInt8 = 0x00
    static let fileKind: UInt8 = 0x01
    /// Filename byte length is stored in a single byte, so names must fit in 255
    /// bytes of UTF-8. iOS filenames in practice are way below that.
    static let maxNameBytes = 255
    /// Used when a stored file name has nothing usable left after sanitizing.
    static let fallbackFileName = "veilix-payload"

    /// The stored name comes from the image, so it is untrusted input that ends
    /// up in a file path and on screen. Keeps it to a single plain path
    /// component: no separators, control characters or text-direction overrides
    /// (which can disguise an extension), and no leading dots.
    static func sanitizedFileName(_ raw: String) -> String {
        let directionControls: ClosedRange<UInt32> = 0x202A...0x202E
        let isolateControls: ClosedRange<UInt32> = 0x2066...0x2069

        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if directionControls.contains(scalar.value)
                || isolateControls.contains(scalar.value)
                || scalar.value == 0x200E
                || scalar.value == 0x200F {
                continue
            }
            let isSeparator = scalar == "/" || scalar == "\\" || scalar == ":"
            let isControl = scalar.properties.generalCategory == .control
            scalars.append(isSeparator || isControl ? "_" : scalar)
        }

        let trimmed = String(scalars)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return trimmed.isEmpty ? fallbackFileName : trimmed
    }

    static func encode(_ payload: Payload) -> Data {
        switch payload {
        case .text(let s):
            var out = Data([textKind])
            out.append(Data(s.utf8))
            return out

        case .file(let name, let data):
            let nameBytes = Data(name.utf8).prefix(maxNameBytes)
            var out = Data()
            out.append(fileKind)
            out.append(UInt8(nameBytes.count))
            out.append(contentsOf: nameBytes)
            out.append(data)
            return out
        }
    }

    static func decode(_ data: Data) throws -> Payload {
        guard let kind = data.first else { throw StegoError.decodingFailed }
        let rest = data.dropFirst()

        switch kind {
        case textKind:
            guard let text = String(data: rest, encoding: .utf8) else {
                throw StegoError.decodingFailed
            }
            return .text(text)

        case fileKind:
            guard let firstByte = rest.first else { throw StegoError.decodingFailed }
            let nameLen = Int(firstByte)
            let afterLen = rest.dropFirst()
            guard afterLen.count >= nameLen else { throw StegoError.decodingFailed }
            let nameBytes = afterLen.prefix(nameLen)
            let fileBytes = afterLen.dropFirst(nameLen)
            guard let name = String(data: nameBytes, encoding: .utf8) else {
                throw StegoError.decodingFailed
            }
            return .file(name: sanitizedFileName(name), data: Data(fileBytes))

        default:
            throw StegoError.decodingFailed
        }
    }
}
