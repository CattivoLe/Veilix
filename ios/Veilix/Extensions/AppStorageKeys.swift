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

    /// Persistent decode brute-force counter — survives app relaunches so
    /// force-quitting can't bypass the lockout.
    static let decodeFailures = "decodeFailures"

    /// Unix epoch (seconds) until which decode attempts are rejected.
    static let decodeLockedUntilEpoch = "decodeLockedUntilEpoch"
}
