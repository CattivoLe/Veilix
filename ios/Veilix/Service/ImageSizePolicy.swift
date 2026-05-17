//
//  ImageSizePolicy.swift
//  Veilix
//
//  User-controllable cap for the long-edge resolution of the carrier image.
//  Smaller = smaller exported PNG, lower capacity. Larger = more room for
//  files, but PNG export can balloon (LSB-encoded photos compress badly).
//

import Foundation

nonisolated enum ImageSizePolicy: Int, CaseIterable, Identifiable, Hashable, Sendable, LocalizedAlgorithm {
    case compact  = 1024
    case standard = 2048
    case large    = 4096
    case original = 0    // 0 = no downscale

    var id: Int { rawValue }

    /// Max long-edge in pixels, or nil to skip downscaling.
    var maxEdge: Int? { rawValue == 0 ? nil : rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .compact:  return L10n.ImageSize.compact
        case .standard: return L10n.ImageSize.standard
        case .large:    return L10n.ImageSize.large
        case .original: return L10n.ImageSize.original
        }
    }

    var shortDescription: LocalizedStringResource {
        switch self {
        case .compact:  return L10n.ImageSize.descCompact
        case .standard: return L10n.ImageSize.descStandard
        case .large:    return L10n.ImageSize.descLarge
        case .original: return L10n.ImageSize.descOriginal
        }
    }

    /// `.original` carries a soft "files can get huge" caveat but the warning
    /// lives in the algorithm summary popover. No hard incompatibility note.
    var crossPlatformNote: LocalizedStringResource? { nil }
}
