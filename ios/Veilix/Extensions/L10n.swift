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
        static let replaceImage  = LocalizedStringResource("Replace image")
    }

    // MARK: - Settings card

    enum Settings {
        static let title       = LocalizedStringResource("Settings")
        static let encryption  = LocalizedStringResource("Encryption")
        static let compression = LocalizedStringResource("Compression")
        static let imageSize   = LocalizedStringResource("Image size")
        /// Row label in the settings card: "Image size" wraps in ru/sr.
        static let imageSizeShort = LocalizedStringResource("Size")
        static let imageSizeSummary = LocalizedStringResource("Limits the long edge before embedding. Bigger images carry more, but the exported PNG grows fast.")
    }

    enum ImageSize {
        static let compact  = LocalizedStringResource("Compact (1024)")
        static let standard = LocalizedStringResource("Standard (2048)")
        static let large    = LocalizedStringResource("Large (4096)")
        static let original = LocalizedStringResource("Original")
        static let descCompact  = LocalizedStringResource("Tiny exports (~1 MB), modest capacity (~170 KB).")
        static let descStandard = LocalizedStringResource("Sweet spot: ~3–5 MB exports, ~700 KB capacity.")
        static let descLarge    = LocalizedStringResource("Heavier exports (~10–15 MB), ~2.7 MB capacity.")
        static let descOriginal = LocalizedStringResource("Keeps native resolution. Exports can grow to 30–50 MB.")
    }

    // MARK: - Contacts

    enum Invite {
        static let title = LocalizedStringResource("Invite to Veilix")
        static let question = LocalizedStringResource("Recipient doesn't have Veilix?")
        static let scan = LocalizedStringResource("Let the other person point their phone's camera at this code. It opens a page where they can get Veilix.")
        static let send = LocalizedStringResource("Send the link")
        static func message(_ link: String) -> LocalizedStringResource {
            LocalizedStringResource("Get Veilix, we can use it to write to each other in secret: \(link)")
        }
        static let note = LocalizedStringResource("Send the invitation ahead of time or in another chat. Next to the picture it gives away that something is hidden there.")
    }

    enum Contacts {
        static let contact = LocalizedStringResource("Contact")
        static let title = LocalizedStringResource("Contacts")
        static let contactChoose = LocalizedStringResource("For: choose a contact")
        static func contactFor(_ name: String) -> LocalizedStringResource {
            LocalizedStringResource("For: \(name)")
        }
        static func contactFrom(_ name: String) -> LocalizedStringResource {
            LocalizedStringResource("From: \(name)")
        }
        static func contactSentTo(_ name: String) -> LocalizedStringResource {
            LocalizedStringResource("You → \(name)")
        }
        static let contactDecryptHint = LocalizedStringResource("Decrypting tries every contact, so there's no need to choose one.")
        static let contactNoneMatched = LocalizedStringResource("No contact matched, or this image has nothing in it.")
        static let contactRequired = LocalizedStringResource("Choose a contact first")
        static let contactsEmpty = LocalizedStringResource("No contacts yet")
        static let contactsStep1 = LocalizedStringResource("Meet in person and open Contacts on both phones.")
        static let contactsStep2 = LocalizedStringResource("One phone shows a code. The other scans it and shows one back.")
        static let contactsStep3 = LocalizedStringResource("Compare the numbers and save the contact. After that you don't need a password.")
        static let contactsRisk = LocalizedStringResource("Anyone who can unlock this phone can open your contacts. Keep what matters most under a password.")
        static let pairStart = LocalizedStringResource("Exchange keys")
        static let pairScan = LocalizedStringResource("Scan")
        static let pairOfferHint = LocalizedStringResource("Let the other phone scan this code, or scan theirs.")
        static let pairResponseHint = LocalizedStringResource("Now the other phone must scan this code.")
        static let pairCameraHint = LocalizedStringResource("Point the camera at the code on the other phone.")
        static let pairCompare = LocalizedStringResource("Compare the numbers")
        static let pairCompareHint = LocalizedStringResource("Both phones must show the same numbers. Compare them in person or by voice.")
        static let pairMatch = LocalizedStringResource("They match")
        static let pairMismatch = LocalizedStringResource("They don't match")
        static let pairDiscarded = LocalizedStringResource("The exchange was discarded. Start again when you're together.")
        static let pairErrorForeign = LocalizedStringResource("This isn't a Veilix code.")
        static let pairErrorNewer = LocalizedStringResource("This code is from a newer Veilix. Update the app.")
        static let pairErrorOwn = LocalizedStringResource("This is your own code.")
        static let pairErrorOther = LocalizedStringResource("This answer is for another code. Start again.")
        static let pairErrorBoth = LocalizedStringResource("Both phones answered at once. Let one of you start.")
        static let pairRestart = LocalizedStringResource("Start over")
        static let contactName = LocalizedStringResource("Contact name")
        static let contactNameTaken = LocalizedStringResource("You already have a contact with this name.")
        static let contactLimit = LocalizedStringResource("You can keep up to 100 contacts.")
        static let save = LocalizedStringResource("Save")
        static let contactRename = LocalizedStringResource("Rename")
        static let contactDelete = LocalizedStringResource("Delete")
        static let contactDeleteTitle = LocalizedStringResource("Delete this contact?")
        static let contactDeleteText = LocalizedStringResource("Pictures from this contact will no longer open on this phone. This can't be undone.")
        static let contactsNeedLock = LocalizedStringResource("Contacts are kept behind your screen lock. Set one up in the phone's settings, then come back.")
        static let authReason = LocalizedStringResource("Open your contacts")
        static let contactsLocked = LocalizedStringResource("Contacts stay locked.")
        static let contactsUnlock = LocalizedStringResource("Open contacts")
        static let contactsNewer = LocalizedStringResource("These contacts were saved by a newer Veilix. Update the app.")
        static let contactsFailed = LocalizedStringResource("Couldn't save. Nothing was changed.")
        static let duressTitle = LocalizedStringResource("Protection from coercion")
        static let duressContactsPassword = LocalizedStringResource("Contacts password")
        static let duressContactsText = LocalizedStringResource("Asked every time after the phone's own unlock, so your face or passcode alone isn't enough. If you forget it, contacts can't be recovered.")
        static let duressOn = LocalizedStringResource("Turn on")
        static let duressOff = LocalizedStringResource("Turn off")
        static let duressChange = LocalizedStringResource("Change")
        static let duressWipeSet = LocalizedStringResource("Set a wipe password")
        static let duressWipeRemove = LocalizedStringResource("Remove the wipe password")
        static let duressWipeText = LocalizedStringResource("Type it instead of the contacts password, or in the password field when decrypting. Veilix erases all contacts, both passwords and everything that's open, and answers as if nothing happened.")
        static let duressWipeLimits = LocalizedStringResource("There is no undo. Pictures in your gallery and chats, saved files and the other person's phone stay as they are. Never hide a picture with this password: opening it would erase everything.")
        static let duressTooShort = LocalizedStringResource("Use at least 8 characters.")
        static let duressNotMatching = LocalizedStringResource("The passwords don't match.")
        static let duressSame = LocalizedStringResource("Choose a password different from the other one.")
        static let duressDone = LocalizedStringResource("Done")
        static let contactsWrongPassword = LocalizedStringResource("Wrong password.")
        static let contactsErase = LocalizedStringResource("Forgot it? Erase contacts")
        static let contactsEraseText = LocalizedStringResource("All contacts and their keys will be erased from this phone. Pictures from them will no longer open.")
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
        static let shareZip    = LocalizedStringResource("Share as ZIP")
        static let generatePassword = LocalizedStringResource("Generate password")
        static let moreInfo    = LocalizedStringResource("More info")
        static let showPassword = LocalizedStringResource("Show password")
        static let hidePassword = LocalizedStringResource("Hide password")
        static let copyPassword = LocalizedStringResource("Copy password")
        static let copyResult  = LocalizedStringResource("Copy result")
        static let clearResult = LocalizedStringResource("Clear result")
        static let clearMessage = LocalizedStringResource("Clear message")
        static let preparingExport = LocalizedStringResource("Preparing export…")
    }

    // MARK: - Message card

    enum Message {
        static let title = LocalizedStringResource("Message")
        /// Attachment chips under the message field. Their VoiceOver labels
        /// keep the longer "Attach file / Attach photo / Record voice".
        static let file  = LocalizedStringResource("File")
        static let photo = LocalizedStringResource("Photo")
        static let voice = LocalizedStringResource("Voice")
    }

    // MARK: - Photo attachment

    enum Photo {
        static let attach   = LocalizedStringResource("Attach photo")
        static let title    = LocalizedStringResource("Photo compression")
        static let size     = LocalizedStringResource("Size")
        static let quality  = LocalizedStringResource("Quality")
        static let fit      = LocalizedStringResource("Fit")
        static let confirm  = LocalizedStringResource("Attach")
        static let doesNotFit = LocalizedStringResource("Doesn't fit")
        static let doesNotFitMessage = LocalizedStringResource("The photo doesn't fit in this image. Choose a larger cover image or increase the size in settings.")
        static let metadataRemoved = LocalizedStringResource("Metadata and location will be removed")
        static let editCompression = LocalizedStringResource("Change compression")
        static let open     = LocalizedStringResource("Open photo")

        static func sizeWithShare(_ size: String, _ percent: Int) -> LocalizedStringResource {
            LocalizedStringResource("\(size) · \(percent)% of capacity")
        }
    }

    enum Voice {
        static let record   = LocalizedStringResource("Record voice")
        static let title    = LocalizedStringResource("Voice note")
        static let noCarrierHint = LocalizedStringResource("Choose an image to see how much fits")
        static let start    = LocalizedStringResource("Start recording")
        static let stop     = LocalizedStringResource("Stop")
        static let rerecord = LocalizedStringResource("Record again")
        static let tooShort = LocalizedStringResource("Recording is too short")
        static let microphoneDenied = LocalizedStringResource("No access to the microphone. Allow it in Settings.")
        static let recordingFailed = LocalizedStringResource("Couldn't record. Try again.")
        static let play     = LocalizedStringResource("Play")
        static let pause    = LocalizedStringResource("Pause")
        static let position = LocalizedStringResource("Playback position")
        static let editHint = LocalizedStringResource("Listen or record again")
        static let quietMark = LocalizedStringResource("Past this mark the note is easier to detect")

        static func fitsUpTo(_ duration: String) -> LocalizedStringResource {
            LocalizedStringResource("Fits up to \(duration)")
        }
        static func quietUpTo(_ duration: String) -> LocalizedStringResource {
            LocalizedStringResource("Unnoticeable up to \(duration)")
        }
        static func upTo(_ duration: String) -> LocalizedStringResource {
            LocalizedStringResource("Up to \(duration)")
        }
        /// "0:42 · 180 KB" under an attached note.
        static func durationAndSize(_ duration: String, _ size: String) -> LocalizedStringResource {
            LocalizedStringResource("\(duration) · \(size)")
        }
    }

    enum Pro {
        static let title    = LocalizedStringResource("Voice notes with Pro")
        static let summary  = LocalizedStringResource("Record a voice note and hide it in a picture under a password. One-time purchase, no subscription.")
        static let alwaysFree = LocalizedStringResource("Extracting and listening are always free.")
        static let restore  = LocalizedStringResource("Restore purchases")
        static let unavailable = LocalizedStringResource("The App Store is unavailable. Try again later.")
        /// Purchase button label while the price can't be loaded.
        static let buyUnavailable = LocalizedStringResource("Purchase unavailable")
        static let pending  = LocalizedStringResource("The purchase is waiting for approval.")
        static let failed   = LocalizedStringResource("The purchase didn't go through.")
        static let nothingToRestore = LocalizedStringResource("No purchases to restore.")

        static func buy(_ price: String) -> LocalizedStringResource {
            LocalizedStringResource("Buy for \(price)")
        }
    }

    // MARK: - Fields

    enum Field {
        static let password   = LocalizedStringResource("Password")
        static let hiddenText = LocalizedStringResource("Enter hidden text")
        static let repeatPassword = LocalizedStringResource("Repeat the password")
        static let repeatPasswordReason = LocalizedStringResource("It can't be recovered later, so make sure there's no typo.")
    }

    enum PasswordStrength {
        static let weak      = LocalizedStringResource("Weak")
        static let fair      = LocalizedStringResource("Fair")
        static let strong    = LocalizedStringResource("Strong")
        static let excellent = LocalizedStringResource("Excellent")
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
        static let secretsCleared   = LocalizedStringResource("Password and secret data were cleared after inactivity.")
        static let stealthHint      = LocalizedStringResource("Received an image with a hidden message? Enter the password and tap Decrypt.")
        static let savePassword     = LocalizedStringResource("Save this password somewhere safe. Without it, the message can't be recovered.")

        static func cannotCarryData(_ format: String) -> LocalizedStringResource {
            LocalizedStringResource("Hiding your own message? Go ahead: the result is saved as PNG. But a \(format) image received from someone can't contain a message: compression destroys it, so ask them to send the image as a file.")
        }
    }

    enum Result {
        static let label = LocalizedStringResource("Hidden message")
    }

    // MARK: - Export warning

    enum Export {
        static let warningTitle  = LocalizedStringResource("Send as a file")
        static let warningBody   = LocalizedStringResource("Use Save to Files, AirDrop or Mail — these keep the hidden data intact. Messages and social networks recompress images and destroy the encrypted text.")
        static let dontShowAgain = LocalizedStringResource("Don't show again")
        static let cancel        = LocalizedStringResource("Cancel")
        static let `continue`    = LocalizedStringResource("Continue")
        static let zipHint       = LocalizedStringResource("For messengers: a ZIP file is delivered as is, without compression. Veilix opens it directly.")
    }

    // MARK: - Accessibility

    /// VoiceOver-facing strings. Kept apart from regular UI copy because they
    /// have different tone (state words, hints) and translation rules.
    enum A11y {
        static let expanded         = LocalizedStringResource("expanded")
        static let collapsed        = LocalizedStringResource("collapsed")
        static let collapseSettings = LocalizedStringResource("Collapse settings")
        static let expandSettings   = LocalizedStringResource("Expand settings")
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

    // MARK: - Share extension

    enum Share {
        static let close = LocalizedStringResource("Close")
        static let tooLarge = LocalizedStringResource("This image is too large to open here. Open it in the Veilix app instead.")
        static func cannotCarryData(_ format: String) -> LocalizedStringResource {
            LocalizedStringResource("A \(format) image can't contain a hidden message: compression destroys it. If someone sent it to you, ask them to send the image as a file.")
        }
        /// The name in quotes is CFBundleDisplayName of VeilixClean.
        static let cleanHint = LocalizedStringResource("To remove the location, date and camera from the photo, choose “Clean Photo” in the share menu.")
    }

    // MARK: - Clean a photo

    enum Clean {
        static let title = LocalizedStringResource("Clean a photo")
        static let cardSubtitle = LocalizedStringResource("Remove the location, date and camera before sending")
        static let intro = LocalizedStringResource("A photo file can tell where and when it was taken and with what device. Veilix shows what it finds and makes a clean copy. The original stays as it is.")
        static let found = LocalizedStringResource("Found in the file")
        static let removed = LocalizedStringResource("Removed")
        static let location = LocalizedStringResource("Where it was taken")
        static let date = LocalizedStringResource("Date and time")
        static let device = LocalizedStringResource("Camera and phone")
        static let other = LocalizedStringResource("Other")
        static let author = LocalizedStringResource("author")
        static let caption = LocalizedStringResource("description")
        static let software = LocalizedStringResource("software")
        static let technical = LocalizedStringResource("technical data")
        static let notFound = LocalizedStringResource("Not found")
        static let present = LocalizedStringResource("Present")
        static let noLocation = LocalizedStringResource("There is no location in the file. The system may have hidden it from Veilix.")
        static let visibleStays = LocalizedStringResource("Only the hidden data of the file is removed. What can be seen in the photo stays.")
        static let stegoWarning = LocalizedStringResource("If an image hides a Veilix message, don't clean it: saving it again can destroy the message, and Veilix can't tell that one is there.")
        static let clean = LocalizedStringResource("Clean")
        static let cleaning = LocalizedStringResource("Cleaning…")
        static let done = LocalizedStringResource("Done. Veilix read the result again: no hidden data is left.")
        static let reencoded = LocalizedStringResource("Some formats can't be cleaned without saving the picture again, so it was saved in high quality.")
        static let lostHDR = LocalizedStringResource("The HDR effect was stored with the hidden data and is gone: the photo has ordinary brightness.")
        static let share = LocalizedStringResource("Share")
        static let saveCopy = LocalizedStringResource("Save a copy")
        static let saved = LocalizedStringResource("The clean copy is in Photos. The original is unchanged.")
        static let photosDenied = LocalizedStringResource("No permission to add to Photos. Allow it in Settings, or tap Share and save the copy to Files.")
        static let saveFailed = LocalizedStringResource("Couldn't save the copy to Photos.")
        static let failed = LocalizedStringResource("Couldn't clean this photo. The original is unchanged.")
        static let tooLarge = LocalizedStringResource("The photo is too large to clean. The original is unchanged.")
        static let tooLargeHere = LocalizedStringResource("The photo is too large to clean here. Open Veilix and choose it there.")
        static let chooseOther = LocalizedStringResource("Choose other photos")

        static func photoCount(_ n: Int) -> LocalizedStringResource {
            LocalizedStringResource("Photos: \(n)")
        }

        static func countOfTotal(_ count: Int, _ total: Int) -> LocalizedStringResource {
            LocalizedStringResource("In \(count) of \(total)")
        }

        static func failedCount(_ n: Int) -> LocalizedStringResource {
            LocalizedStringResource("Not cleaned: \(n). The originals are unchanged.")
        }
    }

    // MARK: - Capacity indicator

    enum Capacity {
        static let exceeded = LocalizedStringResource("Capacity exceeded")
        static let detectable = LocalizedStringResource("Large payloads are easier to detect. For better stealth, use a larger image or hide less.")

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
        static let descNone    = LocalizedStringResource("Data is embedded as-is with a visible marker — anyone can find and extract it.")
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
        static let wrongPasswordOrNoData = LocalizedStringResource("Wrong password, or this image has no hidden data. Images sent as photos through messengers lose it.")
        static let passwordRequired   = LocalizedStringResource("Enter a password or turn off encryption")
        static let passwordsDontMatch = LocalizedStringResource("The passwords don't match. Nothing was embedded.")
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
