//
//  CleanViewController.swift
//  VeilixClean
//
//  "Clean Photo" among the actions of the system share sheet: removes hidden
//  data from the shared photos and hands clean copies on. Kept apart from
//  VeilixShare, whose icon opens hidden messages, so neither gets in the
//  other's way. Photos are cleaned one at a time and mostly without decoding,
//  because extensions run under a tight memory limit.
//

import SwiftUI
import UniformTypeIdentifiers

final class CleanViewController: UIViewController {
    private let model = PhotoCleanupModel(limits: .appExtension)

    override func viewDidLoad() {
        super.viewDidLoad()

        // Whatever is here was left behind by an earlier run that got killed.
        TempExportStore.removeAll()

        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items
            .flatMap { $0.attachments ?? [] }
            .filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }

        let content = PhotoCleanupScreen(model: model, canPickPhotos: false) { [weak self] in
            self?.close()
        }
        let host = UIHostingController(rootView: content)
        addChild(host)
        view.addSubview(host.view)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: self)

        // Closing goes through the button, so temporary files get cleaned up.
        isModalInPresentation = true

        model.load(providers)
    }

    private func close() {
        model.reset()
        TempExportStore.removeAll()
        // Nothing is returned: the app that shared the photos keeps its own.
        extensionContext?.completeRequest(returningItems: nil)
    }
}
