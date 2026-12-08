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
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    Image(systemName: Icons.pro)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(DS.Palette.accent)
                        .frame(width: 72, height: 72)
                        .background(Circle().fill(DS.Palette.chip))
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)

                    Text(L10n.Pro.title)
                        .font(Font.system(.title2, design: .rounded).weight(.semibold))
                        .foregroundStyle(DS.Palette.textPrimary)

                    Text(L10n.Pro.summary)
                        .font(.body)
                        .foregroundStyle(DS.Palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(L10n.Pro.alwaysFree)
                        .font(.footnote)
                        .foregroundStyle(DS.Palette.textSecondary)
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
                            .foregroundStyle(DS.Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(DS.Spacing.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(AppBackground())
            .navigationTitle(Text(verbatim: "Veilix Pro"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Share.close, action: onClose)
                }
            }
        }
        .tint(DS.Palette.accent)
        .presentationDragIndicator(.visible)
        .dsSheetBackground()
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
            } else if loadingProduct {
                ProgressView().tint(DS.Palette.onAccent)
            } else {
                Text(L10n.Pro.buyUnavailable)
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
