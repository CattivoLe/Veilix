//
//  ProStore.swift
//  Veilix
//
//  StoreKit 2 side of Pro. Entitlements are read at launch and whenever a
//  transaction arrives. The app transaction (who bought the paid app) is only
//  asked for when someone without the purchase taps Record, so a launch never
//  waits for the App Store.
//

import Combine
import Foundation
import StoreKit

@MainActor
final class ProStore: ObservableObject {
    static let shared = ProStore()

    enum PurchaseOutcome { case purchased, cancelled, pending, failed }

    @Published private(set) var isUnlocked = false
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false

    private var hasPurchase = false
    /// When the app itself was first obtained; nil until asked for.
    private(set) var originalPurchaseDate: Date?
    private var checkedAppTransaction = false
    private var updatesTask: Task<Void, Never>?

    /// Debug builds can skip the store with the `-VeilixProUnlocked YES` launch
    /// argument, for screenshots and checks in the simulator.
    private var debugUnlocked: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "VeilixProUnlocked")
        #else
        false
        #endif
    }

    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        Task { await refreshEntitlements() }
    }

    /// True when recording is allowed, checking the original purchase of the
    /// app the first time it matters.
    func ensureAccess() async -> Bool {
        if isUnlocked { return true }
        if !checkedAppTransaction {
            await refreshAppTransaction()
        }
        return isUnlocked
    }

    func loadProduct() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [ProAccess.productID]).first
    }

    func purchase() async -> PurchaseOutcome {
        guard let product else { return .failed }
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else { return .failed }
                await transaction.finish()
                await refreshEntitlements()
                return isUnlocked ? .purchased : .failed
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// "Restore purchases": syncs with the App Store, which may ask the user
    /// to sign in.
    func restore() async {
        isBusy = true
        defer { isBusy = false }
        try? await AppStore.sync()
        await refreshEntitlements()
        await refreshAppTransaction()
    }

    func refreshEntitlements() async {
        var purchased = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == ProAccess.productID,
               transaction.revocationDate == nil {
                purchased = true
            }
        }
        hasPurchase = purchased
        updateUnlocked()
    }

    private func refreshAppTransaction() async {
        if case .verified(let app)? = try? await AppTransaction.shared {
            // Outside the App Store (Xcode, sandbox, TestFlight) the original
            // purchase date is a placeholder far in the past, which would
            // unlock Pro for every tester.
            originalPurchaseDate = app.environment == .production ? app.originalPurchaseDate : nil
            checkedAppTransaction = true
        }
        updateUnlocked()
    }

    private func updateUnlocked() {
        isUnlocked = debugUnlocked
            || ProAccess.isUnlocked(hasPurchase: hasPurchase, originalPurchaseDate: originalPurchaseDate)
    }
}
