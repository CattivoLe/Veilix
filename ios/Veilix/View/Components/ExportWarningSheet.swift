//
//  ExportWarningSheet.swift
//  Veilix
//
//  Pre-export reminder that recompression (iMessage, social networks) destroys
//  LSB-embedded data. Holds a "don't show again" toggle that persists via
//  AppStorage.
//

import SwiftUI

struct ExportWarningSheet: View {
    @Binding var dontShowAgain: Bool
    let onCancel: () -> Void
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            Text(L10n.Export.warningBody)
                .font(.subheadline)
                .foregroundStyle(BrandColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(isOn: $dontShowAgain) {
                Text(L10n.Export.dontShowAgain)
                    .font(.callout)
                    .foregroundStyle(BrandColors.textPrimary)
            }
            .tint(BrandColors.violet)

            Spacer(minLength: 4)

            buttons
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(BrandColors.surface)
        .presentationDetents([.height(340)])
        .presentationDragIndicator(.visible)
        .presentationBackground(BrandColors.surface)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: Icons.warning)
                .font(.title2)
                .foregroundStyle(BrandColors.accentGradient)

            Text(L10n.Export.warningTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandColors.textPrimary)
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button(L10n.Export.cancel, action: onCancel)
                .buttonStyle(ExportActionStyle())

            Button(L10n.Export.continue, action: onContinue)
                .buttonStyle(PrimaryActionStyle())
        }
    }
}
