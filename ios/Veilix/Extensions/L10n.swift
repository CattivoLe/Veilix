//
//  L10n.swift
//  Veilix
//
//  Single source of truth for all localized strings. Each constant holds a
//  LocalizedStringResource and works directly with SwiftUI (Text, Button,
//  TextField, accessibilityLabel) and with String(localized:).
//
//  Keys must match entries in `Localizable.xcstrings`.
//

import Foundation

nonisolated enum L10n {

    // MARK: - Image picker

    enum Picker {
        static let fromGallery   = LocalizedStringResource("Photo from gallery")
        static let takePhoto     = LocalizedStringResource("Take a photo")
        static let loadFromFiles = LocalizedStringResource("Load from files")
        static let chooseImage   = LocalizedStringResource("Choose an image")
    }

    // MARK: - Settings card

    enum Settings {
        static let title       = LocalizedStringResource("Settings")
        static let encryption  = LocalizedStringResource("Encryption")
        static let compression = LocalizedStringResource("Compression")
    }

    // MARK: - Actions

    enum Action {
        static let embedText   = LocalizedStringResource("Embed text")
        static let decrypt     = LocalizedStringResource("Decrypt")
        static let exportImage = LocalizedStringResource("Export image")
        static let moreInfo    = LocalizedStringResource("More info")
        static let showPassword = LocalizedStringResource("Show password")
        static let hidePassword = LocalizedStringResource("Hide password")
        static let copyPassword = LocalizedStringResource("Copy password")
    }

    // MARK: - Fields

    enum Field {
        static let password   = LocalizedStringResource("Password")
        static let hiddenText = LocalizedStringResource("Enter hidden text")
    }

    // MARK: - Status messages / loaders

    enum Status {
        static let processing       = LocalizedStringResource("Processing…")
        static let analyzingImage   = LocalizedStringResource("Analyzing image…")
        static let embeddingData    = LocalizedStringResource("Embedding data…")
        static let extractingData   = LocalizedStringResource("Extracting data…")
        static let hiddenDetected   = LocalizedStringResource("Hidden data detected")
        static let doneEmbedded     = LocalizedStringResource("Done. Data embedded.")
        static let enterPassword    = LocalizedStringResource("Enter the password and tap Decrypt.")
    }

    enum Result {
        static let label = LocalizedStringResource("Result:")
    }

    // MARK: - Export warning

    enum Export {
        static let warningTitle  = LocalizedStringResource("Send as a file")
        static let warningBody   = LocalizedStringResource("Use Save to Files, AirDrop or Mail — these keep the hidden data intact. Messages and social networks recompress images and destroy the encrypted text.")
        static let dontShowAgain = LocalizedStringResource("Don't show again")
        static let cancel        = LocalizedStringResource("Cancel")
        static let `continue`    = LocalizedStringResource("Continue")
    }

    // MARK: - Capacity indicator

    enum Capacity {
        static let exceeded = LocalizedStringResource("Capacity exceeded")

        static func usage(used: String, total: String) -> LocalizedStringResource {
            LocalizedStringResource("\(used) of \(total) used")
        }

        static func remainingChars(_ n: Int) -> LocalizedStringResource {
            LocalizedStringResource("~\(n) characters remaining")
        }
    }

    // MARK: - Popovers

    enum Popover {
        static let encryptionSummary = LocalizedStringResource(
            "Protects hidden data from being read without a password. Without it, anyone who opens the picture in Veilix can extract the text."
        )
        static let compressionSummary = LocalizedStringResource(
            "Reduces payload size before encryption — fewer LSB bits used, less detectable."
        )
    }

    // MARK: - Algorithm strings

    enum Encryption {
        static let none        = LocalizedStringResource("No encryption")
        static let descNone    = LocalizedStringResource("Data is embedded as-is — anyone can extract it.")
        static let descAES     = LocalizedStringResource("Industry standard with hardware acceleration on iPhone.")
        static let descChaCha  = LocalizedStringResource("Modern cipher, efficient without AES hardware.")
        static let noteChaCha  = LocalizedStringResource("On Android available from API 28 (Android 9); below — via Tink/Conscrypt.")
    }

    enum Compression {
        static let none      = LocalizedStringResource("No compression")
        static let descNone  = LocalizedStringResource("No compression — uses more LSB bits.")
        static let descZlib  = LocalizedStringResource("Universal, balanced speed and ratio.")
        static let descLZFSE = LocalizedStringResource("Optimized by Apple: faster than zlib, denser.")
        static let descLZMA  = LocalizedStringResource("Maximum compression, slowest.")
        static let noteLZFSE = LocalizedStringResource(
            "Apple proprietary format. On Android requires a JNI-port of lzfse — messages compressed with LZFSE cannot be opened without it."
        )
        static let noteLZMA = LocalizedStringResource(
            "Not in Android SDK; requires an external library (e.g. org.tukaani:xz)."
        )
    }

    // MARK: - Errors

    enum Error {
        static let imageProcessFailed = LocalizedStringResource("Failed to process image")
        static let messageTooLarge    = LocalizedStringResource("Message is too large for this image")
        static let decodeFailed       = LocalizedStringResource("Failed to decode data")
        static let noHiddenData       = LocalizedStringResource("No hidden data in the image")
        static let headerCorrupted    = LocalizedStringResource("Header is corrupted")
        static let unsupportedAlgo    = LocalizedStringResource("Unsupported algorithm")
        static let wrongPassword      = LocalizedStringResource("Wrong password or data is corrupted")
        static let passwordRequired   = LocalizedStringResource("Password is required")
        static let compressionFailed  = LocalizedStringResource("Failed to compress data")
        static let decompressionFailed = LocalizedStringResource("Failed to decompress data")
        static let encryptionFailed   = LocalizedStringResource("Failed to encrypt data")
        static let emptyMessage       = LocalizedStringResource("Message is empty")
        static let imageDecodeFailed  = LocalizedStringResource("Failed to decode image")

        static func unsupportedVersion(_ v: Int) -> LocalizedStringResource {
            LocalizedStringResource("Unsupported format version: \(v)")
        }

        static func fileLoadingError(_ message: String) -> LocalizedStringResource {
            LocalizedStringResource("File loading error: \(message)")
        }
    }
}
