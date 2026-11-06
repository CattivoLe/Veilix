//
//  VeilixApp.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI

@main
struct VeilixApp: App {
    init() {
        // Nothing can be mid-share at launch, so whatever is here was orphaned
        // when the app was killed with a share sheet open.
        TempExportStore.removeAll()
    }

    var body: some Scene {
        WindowGroup {
            MainView()
        }
    }
}
