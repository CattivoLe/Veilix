//
//  StegoTypes.swift
//  Veilix
//

import Foundation

enum EncryptionAlgorithm: UInt8, CaseIterable, Identifiable, Sendable {
    case none = 0
    case aesGCM = 1
    case chaChaPoly = 2

    var id: UInt8 { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Без шифрования"
        case .aesGCM: return "AES-GCM 256"
        case .chaChaPoly: return "ChaCha20-Poly1305"
        }
    }

    var shortDescription: String {
        switch self {
        case .none: return "Данные внедряются как есть — извлечь сможет любой."
        case .aesGCM: return "Индустриальный стандарт, аппаратное ускорение на iPhone."
        case .chaChaPoly: return "Современный шифр, эффективен без AES-ускорителя."
        }
    }

    var requiresPassword: Bool { self != .none }
}

enum CompressionAlgorithm: UInt8, CaseIterable, Identifiable, Sendable {
    case none = 0
    case zlib = 1
    case lzfse = 2
    case lzma = 3

    var id: UInt8 { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Без сжатия"
        case .zlib: return "Zlib (Deflate)"
        case .lzfse: return "LZFSE"
        case .lzma: return "LZMA"
        }
    }

    var shortDescription: String {
        switch self {
        case .none: return "Без сжатия — занимает больше LSB-бит."
        case .zlib: return "Универсальный, средние скорость и плотность."
        case .lzfse: return "Оптимизирован Apple: быстрее zlib, плотнее."
        case .lzma: return "Максимальное сжатие, самый медленный."
        }
    }
}

struct StegoOptions: Sendable {
    var encryption: EncryptionAlgorithm
    var compression: CompressionAlgorithm
    var password: String

    static let `default` = StegoOptions(
        encryption: .aesGCM,
        compression: .zlib,
        password: ""
    )
}

enum StegoError: LocalizedError {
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

    var errorDescription: String? {
        switch self {
        case .imageConversionFailed: return "Не удалось обработать изображение"
        case .messageTooLarge: return "Сообщение слишком большое для этого изображения"
        case .decodingFailed: return "Не удалось декодировать данные"
        case .noHiddenData: return "В изображении нет скрытых данных"
        case .headerCorrupted: return "Заголовок повреждён"
        case .unsupportedVersion(let v): return "Неподдерживаемая версия формата: \(v)"
        case .unsupportedAlgorithm: return "Неподдерживаемый алгоритм"
        case .wrongPasswordOrCorrupted: return "Неверный пароль или данные повреждены"
        case .passwordRequired: return "Требуется пароль"
        case .compressionFailed: return "Не удалось сжать данные"
        case .decompressionFailed: return "Не удалось распаковать данные"
        case .encryptionFailed: return "Не удалось зашифровать данные"
        case .emptyMessage: return "Сообщение пустое"
        }
    }
}
