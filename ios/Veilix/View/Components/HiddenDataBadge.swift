//
//  HiddenDataBadge.swift
//  Veilix
//

import SwiftUI

struct HiddenDataBadge: View {
    let probe: SteganographyService.ProbeResult

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: Icons.hiddenData)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.Status.hiddenDetected)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .background(Color.accentColor.opacity(0.1))
        .cornerRadius(Constants.cornerRadius)
    }

    private var subtitle: String {
        let enc = probe.encryption.map { String(localized: $0.displayName) } ?? "—"
        let comp = probe.compression.map { String(localized: $0.displayName) } ?? "—"
        return "\(enc) · \(comp)"
    }
}

#Preview {
    HiddenDataBadge(probe: .init(hasHiddenData: true))
}
