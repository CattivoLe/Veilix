//
//  PairingScreen.swift
//  Veilix
//
//  Two people exchange keys: a code on each screen, then the same numbers on
//  both. Nothing is saved until the numbers have been compared.
//

import AVFoundation
import Combine
import CoreImage.CIFilterBuiltins
import SwiftUI

final class PairingModel: ObservableObject {
    @Published private(set) var session = PairingSession()
    @Published private(set) var code: String?
    @Published var banner: StatusBanner?
    @Published var isScanning = false
    @Published private(set) var isConfirmed = false
    @Published private(set) var isDiscarded = false
    /// Both phones answered; only starting over helps.
    @Published private(set) var isStuck = false

    nonisolated deinit { }

    var keys: ContactPairing.Keys? { isConfirmed ? session.keys : nil }

    func scanned(_ text: String) {
        guard isScanning else { return }
        isScanning = false
        do {
            try session.scan(text)
            banner = nil
            showCode()
        } catch {
            isStuck = error as? ContactPairing.Failure == .bothAnswered
            banner = .error(Self.message(for: error))
        }
    }

    private func showCode() {
        code = nil
        guard let keys = session.keys else { return }
        Task {
            let digits = await Task.detached(priority: .userInitiated) { try? keys.code() }.value
            // Another scan may have replaced the keys meanwhile.
            if session.keys == keys { code = digits }
        }
    }

    func refresh() { session.refresh() }
    func confirm() { isConfirmed = true }

    func discard() {
        startOver()
        isDiscarded = true
    }

    func startOver() {
        session = PairingSession()
        code = nil
        banner = nil
        isScanning = false
        isConfirmed = false
        isDiscarded = false
        isStuck = false
    }

    func startScanning() async {
        banner = nil
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            banner = .error(L10n.Error.cameraPermissionDenied)
            return
        }
        isScanning = true
    }

    private static func message(for error: Error) -> LocalizedStringResource {
        switch error as? ContactPairing.Failure {
        case .newerVersion: return L10n.Contacts.pairErrorNewer
        case .ownCode: return L10n.Contacts.pairErrorOwn
        case .otherOffer: return L10n.Contacts.pairErrorOther
        case .bothAnswered: return L10n.Contacts.pairErrorBoth
        case .foreign, nil: return L10n.Contacts.pairErrorForeign
        }
    }
}

struct PairingScreen: View {
    @ObservedObject var store: ContactStore
    let onSaved: () -> Void

    @StateObject private var model = PairingModel()
    @State private var name = ""
    @FocusState private var isNaming: Bool

    var body: some View {
        ContactsPage {
            if let banner = model.banner { StatusBannerView(banner: banner) }
            if model.isDiscarded {
                StatusBannerView(banner: .info(L10n.Contacts.pairDiscarded))
                startOverButton
            } else if model.isConfirmed {
                naming
            } else {
                exchange
            }
        }
        .navigationTitle(Text(L10n.Contacts.pairStart))
        .task(id: model.session.qrText) {
            let seconds = model.session.expiresAt.timeIntervalSinceNow
            guard seconds < 24 * 60 * 60 else { return }
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000) + 50_000_000)
            if !Task.isCancelled { model.refresh() }
        }
    }

    private var startOverButton: some View {
        Button(L10n.Contacts.pairRestart) { model.startOver() }
            .buttonStyle(SecondaryActionStyle())
    }

    @ViewBuilder
    private var exchange: some View {
        if model.isScanning {
            QRScannerView(onFound: model.scanned)
                .frame(height: 320)
                .clipShape(RoundedRectangle.dsCard)
            hint(L10n.Contacts.pairCameraHint)
            Button(L10n.Export.cancel) { model.isScanning = false }
                .buttonStyle(SecondaryActionStyle())
        } else {
            if !model.session.qrText.isEmpty {
                QRCodeView(text: model.session.qrText)
                hint(model.session.keys == nil ? L10n.Contacts.pairOfferHint : L10n.Contacts.pairResponseHint)
            }
            if model.isStuck {
                startOverButton
            } else if model.session.keys == nil {
                scanButton.buttonStyle(PrimaryActionStyle())
                InviteButton(title: L10n.Invite.title)
            } else {
                comparison
                if !model.session.qrText.isEmpty { scanButton.buttonStyle(TertiaryActionStyle()) }
            }
        }
    }

    private var scanButton: some View {
        Button(L10n.Contacts.pairScan) { Task { await model.startScanning() } }
    }

    private func hint(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .foregroundStyle(DS.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var comparison: some View {
        VStack(spacing: DS.Spacing.s) {
            CardLabel(text: String(localized: L10n.Contacts.pairCompare))
            if let code = model.code {
                Text(verbatim: Self.grouped(code))
                    .font(.system(.title, design: .monospaced).weight(.semibold))
                    .foregroundStyle(DS.Palette.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .speechSpellsOutCharacters()
            } else {
                ProgressView()
            }
            hint(L10n.Contacts.pairCompareHint)
        }
        .frame(maxWidth: .infinity)
        .dsCard()

        Button(L10n.Contacts.pairMatch) {
            model.confirm()
            isNaming = true
        }
        .buttonStyle(PrimaryActionStyle())
        .disabled(model.code == nil)
        Button(L10n.Contacts.pairMismatch) { model.discard() }
            .buttonStyle(SecondaryActionStyle())
    }

    static func grouped(_ code: String) -> String {
        stride(from: 0, to: code.count, by: 4)
            .map { String(code.dropFirst($0).prefix(4)) }
            .joined(separator: " ")
    }

    @ViewBuilder
    private var naming: some View {
        TextField(String(localized: L10n.Contacts.contactName), text: $name)
            .focused($isNaming)
            .autocorrectionDisabled()
            .foregroundStyle(DS.Palette.textPrimary)
            .padding(DS.Spacing.m)
            .dsField()
            .dsCard()
            .onSubmit(save)
        Button(L10n.Contacts.save, action: save)
            .buttonStyle(PrimaryActionStyle())
            .disabled(ContactBook.normalizedName(name) == nil)
    }

    private func save() {
        guard let keys = model.keys, ContactBook.normalizedName(name) != nil else { return }
        do {
            try store.update { try $0.add(name: name, keys: keys) }
            onSaved()
        } catch {
            model.banner = .error(ContactBook.message(for: error))
        }
    }
}

/// Black on white in both themes, or scanners struggle.
struct QRCodeView: View {
    let text: String

    var body: some View {
        if let image = Self.image(for: text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 260)
                .padding(DS.Spacing.l)
                .background(RoundedRectangle.dsCard.fill(.white))
                .accessibilityLabel(Text(verbatim: "QR"))
        }
    }

    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard
            let output = filter.outputImage,
            let image = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
