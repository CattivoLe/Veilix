//
//  LockoutBanner.swift
//  Veilix
//
//  Live countdown shown while the user is in decode lock-out. Uses
//  TimelineView to redraw every second without spawning Timers manually. When
//  the deadline passes, calls `onExpire` so the parent can clear persistent
//  state (we keep the lock in @AppStorage so it survives app relaunches —
//  closing the app must NOT bypass brute-force protection).
//

import SwiftUI

struct LockoutBanner: View {
    let until: Date
    let onExpire: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(until.timeIntervalSince(context.date).rounded(.up)))
            if remaining > 0 {
                StatusBannerView(
                    banner: .error(L10n.Error.decodeLockedOut(Self.format(seconds: remaining)))
                )
            } else {
                Color.clear
                    .frame(height: 0)
                    .onAppear { onExpire() }
            }
        }
    }

    private static func format(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let m = seconds / 60
        let s = seconds % 60
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    }
}
