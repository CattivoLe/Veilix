//
//  ReviewRequest.swift
//  Veilix
//
//  When to ask for a rating: after the app has been useful a few times, at most
//  once per version. The system decides whether the panel really appears and
//  caps it at three a year.
//

import Foundation

nonisolated struct ReviewRequest {
    static let successesNeeded = 3

    let defaults: UserDefaults
    let version: String

    init(
        defaults: UserDefaults = .standard,
        version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    ) {
        self.defaults = defaults
        self.version = version
    }

    private var isAskedInThisVersion: Bool {
        defaults.string(forKey: AppStorageKeys.reviewRequestedVersion) == version
    }

    /// A picture was sent or saved, or a message was read. Doesn't count past
    /// what is needed: how often Veilix is used is nobody's business.
    func recordSuccess() {
        guard !isAskedInThisVersion else { return }
        let count = defaults.integer(forKey: AppStorageKeys.reviewSuccesses)
        defaults.set(min(count + 1, Self.successesNeeded), forKey: AppStorageKeys.reviewSuccesses)
    }

    /// True once per version, when it's time to ask.
    func takeIfDue() -> Bool {
        guard
            !isAskedInThisVersion,
            defaults.integer(forKey: AppStorageKeys.reviewSuccesses) >= Self.successesNeeded
        else { return false }
        defaults.set(version, forKey: AppStorageKeys.reviewRequestedVersion)
        defaults.removeObject(forKey: AppStorageKeys.reviewSuccesses)
        return true
    }
}
