//
//  StegoTypes.swift
//  Veilix
//

import Foundation

/// Common surface for algorithm enums shown in the settings UI.
/// Lets `AlgorithmRow` be generic over both encryption and compression.
nonisolated protocol LocalizedAlgorithm: CaseIterable, Identifiable, Hashable, Sendable
where AllCases: RandomAccessCollection {
    var displayName: LocalizedStringResource { get }
    var shortDescription: LocalizedStringResource { get }
    var crossPlatformNote: LocalizedStringResource? { get }
}

nonisolated enum EncryptionAlgorithm: UInt8, CaseIterable, Identifiable, Sendable, LocalizedAlgorithm {
    case none = 0
    case aesGCM = 1
    case chaChaPoly = 2

    var id: UInt8 { rawValue }

    /// Brand/technical name — НЕ переводится для AES/ChaCha. "None" локализуется.
    var displayName: LocalizedStringResource {
        switch self {
        case .none: return L10n.Encryption.none
        case .aesGCM: return LocalizedStringResource("AES-256-GCM")
        case .chaChaPoly: return LocalizedStringResource("ChaCha20-Poly1305")
        }
    }

    var shortDescription: LocalizedStringResource {
        switch self {
        case .none: return L10n.Encryption.descNone
        case .aesGCM: return L10n.Encryption.descAES
        case .chaChaPoly: return L10n.Encryption.descChaCha
        }
    }

    /// Совместимость при будущем порте на Android.
    /// nil — алгоритм полностью переносимый.
    var crossPlatformNote: LocalizedStringResource? {
        switch self {
        case .none: return nil
        case .aesGCM: return nil // javax.crypto "AES/GCM/NoPadding" — везде
        case .chaChaPoly: return L10n.Encryption.noteChaCha
        }
    }

    var requiresPassword: Bool { self != .none }
}

nonisolated enum CompressionAlgorithm: UInt8, CaseIterable, Identifiable, Sendable, LocalizedAlgorithm {
    case none = 0
    case zlib = 1
    case lzfse = 2
    case lzma = 3

    var id: UInt8 { rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .none: return L10n.Compression.none
        case .zlib: return LocalizedStringResource("Zlib (Deflate)")
        case .lzfse: return LocalizedStringResource("LZFSE")
        case .lzma: return LocalizedStringResource("LZMA")
        }
    }

    var shortDescription: LocalizedStringResource {
        switch self {
        case .none: return L10n.Compression.descNone
        case .zlib: return L10n.Compression.descZlib
        case .lzfse: return L10n.Compression.descLZFSE
        case .lzma: return L10n.Compression.descLZMA
        }
    }

    /// Совместимость при будущем порте на Android.
    /// nil — алгоритм полностью переносимый.
    var crossPlatformNote: LocalizedStringResource? {
        switch self {
        case .none: return nil
        case .zlib: return nil // raw DEFLATE — Inflater(nowrap = true)
        case .lzfse: return L10n.Compression.noteLZFSE
        case .lzma: return L10n.Compression.noteLZMA
        }
    }
}

/// What a hidden payload is locked with.
nonisolated enum StegoSecret: Sendable {
    case password(String)
    /// A 32-byte key agreed with a contact.
    case contact(Data)
}

nonisolated struct StegoOptions: Sendable {
    var encryption: EncryptionAlgorithm
    var compression: CompressionAlgorithm
    var password: String
    /// Long-edge pixel cap before embedding. nil = keep original resolution.
    var maxImageEdge: Int?
    /// Locks the payload for a contact instead of with the password.
    var contactKey: Data? = nil

    var secret: StegoSecret { contactKey.map(StegoSecret.contact) ?? .password(password) }

    static let `default` = StegoOptions(
        encryption: .aesGCM,
        compression: .zlib,
        password: "",
        maxImageEdge: 2048
    )
}

nonisolated enum StegoError: LocalizedError {
    case imageConversionFailed
    case messageTooLarge
    case decodingFailed
    case noHiddenData
    case headerCorrupted
    case unsupportedVersion(UInt8)
    case unsupportedAlgorithm
    case wrongPasswordOrCorrupted
    case passwordRequired
    case compressionFailed
    case decompressionFailed
    case encryptionFailed
    case emptyMessage
    case pngExportFailed
    case cameraPermissionDenied
    case decodeLockedOut(secondsRemaining: Int)

    var errorDescription: String? {
        String(localized: resource)
    }

    private var resource: LocalizedStringResource {
        switch self {
        case .imageConversionFailed:    return L10n.Error.imageProcessFailed
        case .messageTooLarge:          return L10n.Error.messageTooLarge
        case .decodingFailed:           return L10n.Error.decodeFailed
        case .noHiddenData:             return L10n.Error.noHiddenData
        case .headerCorrupted:          return L10n.Error.headerCorrupted
        case .unsupportedVersion(let v): return L10n.Error.unsupportedVersion(Int(v))
        case .unsupportedAlgorithm:     return L10n.Error.unsupportedAlgo
        case .wrongPasswordOrCorrupted: return L10n.Error.wrongPassword
        case .passwordRequired:         return L10n.Error.passwordRequired
        case .compressionFailed:        return L10n.Error.compressionFailed
        case .decompressionFailed:      return L10n.Error.decompressionFailed
        case .encryptionFailed:         return L10n.Error.encryptionFailed
        case .emptyMessage:             return L10n.Error.emptyMessage
        case .pngExportFailed:          return L10n.Error.pngExportFailed
        case .cameraPermissionDenied:   return L10n.Error.cameraPermissionDenied
        case .decodeLockedOut(let s):   return L10n.Error.decodeLockedOut(formatLockDuration(s))
        }
    }

    /// Human-friendly compact duration: "42s", "1m", "1m 30s", "10m".
    private func formatLockDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let m = seconds / 60
        let s = seconds % 60
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    }
}
