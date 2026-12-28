//
//  SensitivePasteboard.swift
//  Veilix
//
//  Clipboard writes for secrets: stays on this device (no Universal Clipboard)
//  and expires on its own instead of lingering for every other app to read.
//

import UIKit

enum SensitivePasteboard {
    private static let lifetime: TimeInterval = 60

    static func copy(_ text: String) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: text]],
            options: [
                .localOnly: true,
                .expirationDate: Date().addingTimeInterval(lifetime)
            ]
        )
    }
}
