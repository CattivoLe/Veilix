//
//  FocusField.swift
//  Veilix
//

import Foundation

/// Shared focus identifier for inputs in `MainView`. Top-level so that subviews
/// can accept `@FocusState.Binding<FocusField?>`.
enum FocusField: Hashable {
    case message
    case password
}
