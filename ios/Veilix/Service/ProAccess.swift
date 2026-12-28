//
//  ProAccess.swift
//  Veilix
//
//  Who may record voice notes. Pro is a one-time purchase; people who bought
//  the app while it was paid get it for free. The build number was always 1,
//  so the original purchase date tells them apart, not the app version.
//

import Foundation

nonisolated enum ProAccess {
    static let productID = "cattivole.Veilix.pro"

    /// The app was free from this moment at the latest: version 1.1 came out
    /// on 2026-11-10 without a price. Anyone who got it before has paid.
    static let freeSince = Date(timeIntervalSince1970: 1_794_355_200) // 2026-11-11 00:00 UTC

    static func isUnlocked(hasPurchase: Bool, originalPurchaseDate: Date?) -> Bool {
        if hasPurchase { return true }
        guard let originalPurchaseDate else { return false }
        return originalPurchaseDate < freeSince
    }
}
