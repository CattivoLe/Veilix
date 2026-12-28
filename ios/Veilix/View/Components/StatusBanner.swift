//
//  StatusBanner.swift
//  Veilix
//
//  Replaces the previous plain `statusMessage: String?` slot. Banners carry a
//  semantic kind (info / success / error) so we can show the right icon and
//  color — errors stop looking like polite hints.
//

import SwiftUI

struct StatusBanner: Identifiable, Equatable {
    enum Kind: Equatable {
        case info
        case success
        case error
    }

    let id = UUID()
    let kind: Kind
    let text: String

    static func info(_ resource: LocalizedStringResource) -> StatusBanner {
        .init(kind: .info, text: String(localized: resource))
    }

    static func success(_ resource: LocalizedStringResource) -> StatusBanner {
        .init(kind: .success, text: String(localized: resource))
    }

    static func error(_ resource: LocalizedStringResource) -> StatusBanner {
        .init(kind: .error, text: String(localized: resource))
    }

    static func error(text: String) -> StatusBanner {
        .init(kind: .error, text: text)
    }
}

struct StatusBannerView: View {
    let banner: StatusBanner

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.s + 2) {
            Image(systemName: iconName)
                .foregroundStyle(tint)
                .imageScale(.medium)

            Text(banner.text)
                .font(.footnote)
                .foregroundStyle(DS.Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, DS.Spacing.m)
        .background(RoundedRectangle.dsField.fill(DS.Palette.tint(tint)))
        .accessibilityElement(children: .combine)
    }

    private var iconName: String {
        switch banner.kind {
        case .info:    return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .error:   return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch banner.kind {
        case .info:    return DS.Palette.accent
        case .success: return DS.Palette.success
        case .error:   return DS.Palette.danger
        }
    }
}
