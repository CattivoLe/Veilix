//
//  OnChangeCompat.swift
//  Veilix
//
//  `onChange(of:_:)` with the two-parameter closure is iOS 17+, and the
//  one-parameter form it replaced is deprecated there. We support iOS 16.7,
//  so route through a shim instead of sprinkling `#available` over the view
//  body — and instead of eating a deprecation warning on every call site.
//

import SwiftUI

extension View {
    /// Runs `action` with the new value whenever `value` changes.
    @ViewBuilder
    func onChangeCompat<V: Equatable>(of value: V, _ action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, *) {
            onChange(of: value) { _, new in action(new) }
        } else {
            onChange(of: value) { new in action(new) }
        }
    }
}
