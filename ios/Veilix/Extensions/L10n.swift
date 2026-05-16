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
        static let embedFile   = LocalizedStringResource("Embed file")
        static let attachFile  = LocalizedStringResource("Attach file")
        static let detachFile  = LocalizedStringResource("Remove attachment")
        static let saveFile    = LocalizedStringResource("Save file")
        static let decrypt     = LocalizedStringResource("Decrypt")
        static let exportImage = LocalizedStringResource("Export image")
        static let moreInfo    = LocalizedStringResource("More info")
        static let showPassword = LocalizedStringResource("Show password")
        static let hidePassword = LocalizedStringResource("Hide password")
        static let copyPassword = LocalizedStringResource("Copy password")
        static let copyResult  = LocalizedStringResource("Copy result")
        static let clearResult = LocalizedStringResource("Clear result")
        static let clearMessage = LocalizedStringResource("Clear message")
        static let preparingExport = LocalizedStringResource("Preparing export…")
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
        static let openingImage     = LocalizedStringResource("Opening image…")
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

    // MARK: - Onboarding tour

    enum Tour {
        static let next   = LocalizedStringResource("Next")
        static let done   = LocalizedStringResource("Done")
        static let skip   = LocalizedStringResource("Skip")

        static let pickerTitle = LocalizedStringResource("Start with an image")
        static let pickerBody  = LocalizedStringResource("Tap here to pick from gallery, camera, or files. The image becomes the carrier for your hidden message or file.")

        static let settingsTitle = LocalizedStringResource("Pick encryption")
        static let settingsBody  = LocalizedStringResource("AES-256-GCM is the safe default. Add a password — without it, nobody can read the hidden content back.")

        static let messageTitle = LocalizedStringResource("Add your secret")
        static let messageBody  = LocalizedStringResource("Type a message or attach a file with the paperclip — Veilix compresses, encrypts, and weaves it into the image's pixels invisibly.")

        static let actionsTitle = LocalizedStringResource("Embed and extract")
        static let actionsBody  = LocalizedStringResource("Tap Embed to hide your message or file inside the image. Later you can open any Veilix-encoded image and tap Decrypt to read it back.")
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
            "Protects hidden data from being read without a password. Without it, anyone who opens the image in Veilix can extract the contents."
        )
        static let compressionSummary = LocalizedStringResource(
            "Shrinks the payload before encryption — fewer LSB bits used, less detectable, room for larger files."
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
        static let pngExportFailed = LocalizedStringResource("Couldn't prepare the image for export")
        static let cameraPermissionDenied = LocalizedStringResource("Camera access is disabled. Enable it in Settings.")
        static func decodeLockedOut(_ duration: String) -> LocalizedStringResource {
            LocalizedStringResource("Too many attempts. Try again in \(duration).")
        }
        static let imageProcessFailed = LocalizedStringResource("Failed to process image")
        static let messageTooLarge    = LocalizedStringResource("Payload is too large for this image")
        static let decodeFailed       = LocalizedStringResource("Failed to decode data")
        static let noHiddenData       = LocalizedStringResource("No hidden data in the image")
        static let headerCorrupted    = LocalizedStringResource("Header is corrupted")
        static let unsupportedAlgo    = LocalizedStringResource("Unsupported algorithm")
        static let wrongPassword      = LocalizedStringResource("Wrong password or data is corrupted")
        static let passwordRequired   = LocalizedStringResource("Password is required")
        static let compressionFailed  = LocalizedStringResource("Failed to compress data")
        static let decompressionFailed = LocalizedStringResource("Failed to decompress data")
        static let encryptionFailed   = LocalizedStringResource("Failed to encrypt data")
        static let emptyMessage       = LocalizedStringResource("Nothing to embed")
        static let imageDecodeFailed  = LocalizedStringResource("Failed to decode image")

        static func unsupportedVersion(_ v: Int) -> LocalizedStringResource {
            LocalizedStringResource("Unsupported format version: \(v)")
        }

        static func fileLoadingError(_ message: String) -> LocalizedStringResource {
            LocalizedStringResource("File loading error: \(message)")
        }
    }
}
