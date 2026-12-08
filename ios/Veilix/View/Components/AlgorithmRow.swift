//
//  AlgorithmRow.swift
//  Veilix
//
//  Reusable row used for both Encryption and Compression pickers in the
//  settings card. Owns its popover-visibility state internally.
//

import SwiftUI

struct AlgorithmRow<Algo: LocalizedAlgorithm>: View {
    let title: LocalizedStringResource
    /// A shorter row label when the title doesn't fit next to the picker;
    /// the info popover keeps the full title.
    var label: LocalizedStringResource? = nil
    let summary: LocalizedStringResource
    @Binding var selection: Algo

    @State private var showInfo = false

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(label ?? title)
                .font(.subheadline)
                .foregroundStyle(DS.Palette.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)

            InfoButton(isPresented: $showInfo) {
                InfoPopover(
                    title: title,
                    summary: summary,
                    items: Algo.allCases.map { algo in
                        InfoPopover.Item(
                            name: algo.displayName,
                            description: algo.shortDescription,
                            warning: algo.crossPlatformNote
                        )
                    }
                )
            }

            Spacer(minLength: 0)

            Picker("", selection: $selection) {
                ForEach(Algo.allCases) { algo in
                    Text(algo.displayName).tag(algo)
                }
            }
            .tint(DS.Palette.accent)
            .labelsHidden()
            .fixedSize()
        }
    }
}

#Preview {
    AlgorithmRow(
        title: "Title",
        summary: "Summary",
        selection: .constant(EncryptionAlgorithm.none)
    )
    .padding()
    .background(AppBackground())
}
