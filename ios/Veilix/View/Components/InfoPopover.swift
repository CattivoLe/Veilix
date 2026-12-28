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
                .foregroundStyle(DS.Palette.textSecondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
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
                    .font(DS.Typography.sheetTitle)
                    .foregroundStyle(DS.Palette.textPrimary)

                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(items) { item in
                        itemRow(item)
                    }
                }
            }
            .padding(DS.Spacing.xl)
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
                .foregroundStyle(DS.Palette.textPrimary)
            Text(item.description)
                .font(.caption)
                .foregroundStyle(DS.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let warning = item.warning {
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: Icons.warning)
                        .imageScale(.small)
                    Text(warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption2)
                .foregroundStyle(DS.Palette.warning)
            }
        }
    }
}
