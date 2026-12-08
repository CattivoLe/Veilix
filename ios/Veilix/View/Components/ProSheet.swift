//
//  ProSheet.swift
//  Veilix
//
//  Offers Pro when someone without it taps Record: what it gives, the price
//  from the App Store, Buy and Restore. Calls `onUnlocked` as soon as Pro
//  becomes available, whichever way.
//

import StoreKit
import SwiftUI

struct ProSheet: View {
    @ObservedObject var store: ProStore
    let onClose: () -> Void
    let onUnlocked: () -> Void

    @State private var message: LocalizedStringResource?
    @State private var loadingProduct = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: Icons.pro)
                        .font(.system(size: 44))
                        .foregroundStyle(BrandColors.cyan)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)

                    Text(L10n.Pro.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(BrandColors.textPrimary)

                    Text(L10n.Pro.summary)
                        .font(.body)
                        .foregroundStyle(BrandColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(L10n.Pro.alwaysFree)
                        .font(.footnote)
                        .foregroundStyle(BrandColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    buyButton

                    Button(L10n.Pro.restore) {
                        Task { await restore() }
                    }
                    .buttonStyle(SecondaryActionStyle())
                    .disabled(store.isBusy)

                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(BrandColors.surface)
            .navigationTitle(Text(verbatim: "Veilix Pro"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Share.close, action: onClose)
                }
            }
        }
        .tint(BrandColors.cyan)
        .presentationDragIndicator(.visible)
        .presentationBackground(BrandColors.surface)
        .preferredColorScheme(.dark)
        .task {
            await store.loadProduct()
            loadingProduct = false
            if store.product == nil { message = L10n.Pro.unavailable }
        }
        .onChangeCompat(of: store.isUnlocked) { unlocked in
            if unlocked { onUnlocked() }
        }
    }

    @ViewBuilder
    private var buyButton: some View {
        Button {
            Task { await buy() }
        } label: {
            if let product = store.product {
                Text(L10n.Pro.buy(product.displayPrice))
            } else {
                ProgressView().tint(BrandColors.textPrimary)
                    .opacity(loadingProduct ? 1 : 0)
            }
        }
        .buttonStyle(PrimaryActionStyle())
        .disabled(store.product == nil || store.isBusy)
    }

    private func buy() async {
        message = nil
        switch await store.purchase() {
        case .purchased: onUnlocked()
        case .pending: message = L10n.Pro.pending
        case .failed: message = L10n.Pro.failed
        case .cancelled: break
        }
    }

    private func restore() async {
        message = nil
        await store.restore()
        if store.isUnlocked {
            onUnlocked()
        } else {
            message = L10n.Pro.nothingToRestore
        }
    }
}
