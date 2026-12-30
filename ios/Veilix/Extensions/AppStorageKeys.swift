//
//  AppStorageKeys.swift
//  Veilix
//
//  Centralised keys for `@AppStorage` (UserDefaults under the hood) — avoids
//  typo-prone string literals and makes a rename / migration a one-stop edit.
//

import Foundation

nonisolated enum AppStorageKeys {
    /// User opted out of the "send as a file" reminder before sharing.
    static let hideExportWarning = "hideExportWarning"

    /// First-run interactive tour has been completed or skipped.
    static let hasSeenOnboarding = "hasSeenOnboarding"

    /// User-chosen `ImageSizePolicy.rawValue` for the carrier-image downscale cap.
    static let imageSizePolicy = "imageSizePolicy"

    /// Long edge preset (px) last used for a photo attachment.
    static let photoAttachmentMaxEdge = "photoAttachmentMaxEdge"

    /// JPEG quality (percent) last used for a photo attachment.
    static let photoAttachmentQuality = "photoAttachmentQuality"

    /// Times something was hidden and sent, or read, since the last request
    /// for a rating. Stops growing once a request is due.
    static let reviewSuccesses = "reviewSuccesses"

    /// App version in which a rating was last requested.
    static let reviewRequestedVersion = "reviewRequestedVersion"

    /// This install has looked at the keychain once and dropped what an earlier
    /// install left there.
    static let contactsInstalled = "contactsInstalled"

    /// Where 2.0.1 and earlier kept the wrong-password counter. User defaults
    /// go into device backups, and the counter names an image, so it moved to
    /// `DecodeBackoffStore`. Only deleted now.
    static let legacyDecodeBackoff = [
        "decodeFailures", "decodeLockedUntilEpoch", "decodeFailureImageID", "decodeLastFailureEpoch"
    ]
}
