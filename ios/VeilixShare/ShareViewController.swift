//
//  ShareViewController.swift
//  VeilixShare
//
//  Entry point of the share extension: "Decrypt" in the system share sheet of
//  Photos, Files, Mail and messengers. iOS gives a share extension no supported
//  way to open its app, so decrypting happens right here. Embedding stays in the
//  app, because extensions run under a much tighter memory limit.
//

import SwiftUI
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        // Whatever is here was left behind by an earlier run that got killed.
        TempExportStore.removeAll()

        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let provider = items
            .flatMap { $0.attachments ?? [] }
            .first { provider in
                ShareDecryptModel.acceptedTypes.contains {
                    provider.hasItemConformingToTypeIdentifier($0.identifier)
                }
            }

        let content = ShareDecryptView(provider: provider) { [weak self] in
            TempExportStore.removeAll()
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
        let host = UIHostingController(rootView: content)
        addChild(host)
        view.addSubview(host.view)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: self)

        // `preferredColorScheme` doesn't reach this far: the host app's own
        // style would win, leaving dark text on the dark background.
        overrideUserInterfaceStyle = .dark

        // Closing goes through the button, so temporary files get cleaned up.
        isModalInPresentation = true
    }
}
