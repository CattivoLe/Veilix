//
//  PrivacyCoverWindow.swift
//  Veilix
//
//  Shows `PrivacyCover` in a window of its own, above sheets, full-screen
//  covers and alerts. A cover inside the main view lies under all of them, so
//  the app switcher would still show an open photo or recording.
//

import SwiftUI

extension View {
    /// Covers the whole scene while it isn't active.
    /// `staysVisibleWhenInactive` is asked when the scene only loses focus, for
    /// system panels that belong to what is on screen, such as the App Store
    /// purchase. Leaving the app covers it regardless.
    func privacyCovered(staysVisibleWhenInactive: @escaping () -> Bool = { false }) -> some View {
        background(PrivacyCoverAnchor(staysVisibleWhenInactive: staysVisibleWhenInactive))
    }
}

/// Finds the scene the view is in and hands it to the coordinator.
private struct PrivacyCoverAnchor: UIViewRepresentable {
    let staysVisibleWhenInactive: () -> Bool

    func makeCoordinator() -> PrivacyCoverController {
        PrivacyCoverController(staysVisibleWhenInactive: staysVisibleWhenInactive)
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.onScene = { [weak controller = context.coordinator] in controller?.observe($0) }
        return view
    }

    func updateUIView(_ view: AnchorView, context: Context) { }

    final class AnchorView: UIView {
        var onScene: ((UIWindowScene) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { onScene?(scene) }
        }
    }
}

/// Listens to the scene itself rather than to SwiftUI's `scenePhase`: views
/// under a full-screen cover are out of the window and may not be updated.
final class PrivacyCoverController: NSObject {
    private let staysVisibleWhenInactive: () -> Bool
    private weak var scene: UIWindowScene?
    private(set) var coverWindow: UIWindow?

    init(staysVisibleWhenInactive: @escaping () -> Bool) {
        self.staysVisibleWhenInactive = staysVisibleWhenInactive
    }

    // An isolated deinit crashes on some systems when the last reference goes
    // away outside a task ("pointer being freed was not allocated").
    nonisolated deinit { }

    func observe(_ scene: UIWindowScene) {
        guard scene !== self.scene else { return }
        let center = NotificationCenter.default
        center.removeObserver(self)
        self.scene = scene
        center.addObserver(self, selector: #selector(willDeactivate), name: UIScene.willDeactivateNotification, object: scene)
        center.addObserver(self, selector: #selector(didEnterBackground), name: UIScene.didEnterBackgroundNotification, object: scene)
        center.addObserver(self, selector: #selector(didActivate), name: UIScene.didActivateNotification, object: scene)
    }

    @objc private func willDeactivate() {
        if !staysVisibleWhenInactive() { cover() }
    }

    @objc private func didEnterBackground() { cover() }

    @objc private func didActivate() {
        coverWindow?.isHidden = true
        coverWindow = nil
    }

    private func cover() {
        guard coverWindow == nil, let scene else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: PrivacyCover())
        // Shown without becoming key, so the keyboard and focus stay put.
        window.isHidden = false
        coverWindow = window
    }
}
