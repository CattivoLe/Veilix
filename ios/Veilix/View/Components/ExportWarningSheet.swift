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
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            header

            Text(L10n.Export.warningBody)
                .font(.subheadline)
                .foregroundStyle(DS.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(isOn: $dontShowAgain) {
                Text(L10n.Export.dontShowAgain)
                    .font(.callout)
                    .foregroundStyle(DS.Palette.textPrimary)
            }
            .tint(DS.Palette.accent)

            Spacer(minLength: 4)

            buttons
        }
        .padding(DS.Spacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .dsSheetBackground()
    }

    private var header: some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: Icons.warning)
                .font(.title3.weight(.semibold))
                .foregroundStyle(DS.Palette.warning)
                .frame(width: 44, height: 44)
                .background(Circle().fill(DS.Palette.tint(DS.Palette.warning)))

            Text(L10n.Export.warningTitle)
                .font(DS.Typography.sheetTitle)
                .foregroundStyle(DS.Palette.textPrimary)
        }
    }

    private var buttons: some View {
        HStack(spacing: DS.Spacing.m) {
            Button(L10n.Export.cancel, action: onCancel)
                .buttonStyle(SecondaryActionStyle(prominent: true))

            Button(L10n.Export.continue, action: onContinue)
                .buttonStyle(PrimaryActionStyle())
        }
    }
}
