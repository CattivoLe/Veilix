//
//  HiddenDataBadge.swift
//  Veilix
//
//  The mark for an image that carries hidden data: a tag laid over the image
//  and a line with the detected algorithms under it.
//

import SwiftUI

/// "Hidden data" capsule placed over the bottom-left corner of the carrier.
struct HiddenDataTag: View {
    var body: some View {
        Label {
            Text(L10n.Status.hiddenDetected)
        } icon: {
            Image(systemName: Icons.hiddenData)
        }
        .font(DS.Typography.label)
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, DS.Spacing.m)
        .padding(.vertical, DS.Spacing.s - 2)
        .background(.ultraThinMaterial, in: Capsule())
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }
}

/// The algorithms found in the hidden data, shown under the carrier.
struct HiddenDataSummary: View {
    let probe: SteganographyService.ProbeResult

    var body: some View {
        Text(subtitle)
            .font(.caption)
            .foregroundStyle(DS.Palette.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Spacing.xs)
    }

    private var subtitle: String {
        let enc = probe.encryption.map { String(localized: $0.displayName) } ?? "—"
        let comp = probe.compression.map { String(localized: $0.displayName) } ?? "—"
        return "\(enc) · \(comp)"
    }
}

#Preview {
    VStack {
        HiddenDataTag()
        HiddenDataSummary(probe: .init(hasHiddenData: true))
    }
    .padding()
    .background(AppBackground())
}
