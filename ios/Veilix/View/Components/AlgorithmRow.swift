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
    let summary: LocalizedStringResource
    @Binding var selection: Algo

    @State private var showInfo = false

    var body: some View {
        HStack {
            Text(title)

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

            Spacer()

            Picker("", selection: $selection) {
                ForEach(Algo.allCases) { algo in
                    Text(algo.displayName).tag(algo)
                }
            }
            .tint(BrandColors.textSecondary)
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
    .background(.gray)
}
