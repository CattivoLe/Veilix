//
//  InfoPopover.swift
//  Veilix
//
//  Tap an `InfoButton` to reveal an `InfoPopover` with a domain summary and
//  per-item descriptions. Used for the encryption/compression tooltips.
//

import SwiftUI

struct InfoButton<Content: View>: View {
    @Binding var isPresented: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: Icons.info)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.Action.moreInfo))
        .popover(isPresented: $isPresented) {
            content()
                .presentationCompactAdaptation(.popover)
        }
    }
}

struct InfoPopover: View {
    struct Item: Identifiable {
        let name: LocalizedStringResource
        let description: LocalizedStringResource
        let warning: LocalizedStringResource?
        /// `LocalizedStringResource` не Hashable — для id используем строковое представление.
        var id: String { String(localized: name) }
    }

    let title: LocalizedStringResource
    let summary: LocalizedStringResource
    let items: [Item]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.headline)

                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(items) { item in
                        itemRow(item)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 300, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.automatic)
    }

    @ViewBuilder
    private func itemRow(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.name)
                .font(.subheadline.weight(.semibold))
            Text(item.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let warning = item.warning {
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: Icons.warning)
                        .imageScale(.small)
                    Text(warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption2)
                .foregroundStyle(.orange)
            }
        }
    }
}
