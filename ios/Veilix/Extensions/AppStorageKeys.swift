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

    /// Wrong-password counter for the image in `decodeFailureImageID` —
    /// survives app relaunches so force-quitting doesn't reset the back-off.
    static let decodeFailures = "decodeFailures"

    /// Unix epoch (seconds) until which decode attempts on that image wait.
    static let decodeLockedUntilEpoch = "decodeLockedUntilEpoch"

    /// Header salt of the image the counter belongs to.
    static let decodeFailureImageID = "decodeFailureImageID"

    /// Unix epoch (seconds) of the last wrong password; old failures expire.
    static let decodeLastFailureEpoch = "decodeLastFailureEpoch"
}
