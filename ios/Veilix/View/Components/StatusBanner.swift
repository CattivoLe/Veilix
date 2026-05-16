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
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(tint)
                .imageScale(.medium)

            Text(banner.text)
                .font(.footnote)
                .foregroundStyle(BrandColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(tint.opacity(0.35), lineWidth: 1)
        )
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
        case .info:    return BrandColors.cyan
        case .success: return .green
        case .error:   return .red
        }
    }
}
