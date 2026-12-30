//
//  ShareSheet.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    /// Called when the user has sent or saved the items, not when they cancel.
    var onCompleted: () -> Void = { }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = { _, completed, _, _ in
            if completed { onCompleted() }
        }
        return controller
    }

    func updateUIViewController(
        _ uiViewController: UIActivityViewController,
        context: Context
    ) { }
}
