//
//  Icons.swift
//  Veilix
//
//  Centralized SF Symbol names. Reference via Icons.X — never hardcode strings
//  at call sites. Keep names semantic (what the icon means in this app),
//  not visual (what shape the SF Symbol has).
//

import Foundation

nonisolated enum Icons {
    /// Bagde shown when an image has hidden data inside.
    static let hiddenData = "lock.fill"

    /// Round button over the carrier that picks another image.
    static let replaceImage = "arrow.triangle.2.circlepath"

    /// Empty carrier placeholder.
    static let carrierPlaceholder = "photo.on.rectangle.angled"

    /// Inline cross-platform / compatibility warning marker.
    static let warning = "exclamationmark.triangle.fill"

    /// Info popover trigger ("tooltip" button).
    static let info = "info.circle"

    /// Password visibility toggle — when password is currently hidden.
    static let passwordReveal = "eye"

    /// Password visibility toggle — when password is currently visible.
    static let passwordHide = "eye.slash"

    /// Shown over the content while the app is in the app switcher.
    static let privacyCover = "eye.slash.fill"

    /// Fills the password field with a random password.
    static let generatePassword = "dice"

    /// Idle state of the copy-to-clipboard button.
    static let copy = "doc.on.doc"

    /// "Copied!" confirmation state of the copy button.
    static let copied = "checkmark"

    /// "Attach a file" affordance under the message field.
    static let attachment = "paperclip"

    /// "Attach photo" next to the paperclip.
    static let photoAttachment = "photo.badge.plus"

    /// "Record voice" next to the photo button.
    static let voiceRecord = "mic.fill"

    /// An attached or extracted voice note.
    static let voiceNote = "waveform"

    /// Audio playback controls.
    static let play = "play.fill"
    static let pause = "pause.fill"
    static let stop = "stop.fill"

    /// Pro purchase sheet.
    static let pro = "mic.badge.plus"

    /// Note that a hidden photo loses its metadata.
    static let metadataRemoved = "location.slash"

    /// "Clean a photo" and the rows of what was found in it.
    static let cleanPhoto = "location.slash"
    static let foundLocation = "mappin.and.ellipse"
    static let foundDate = "calendar"
    static let foundDevice = "camera"
    static let foundOther = "text.below.photo"

    /// Leads to another screen.
    static let forward = "chevron.right"

    /// Reopens the compression sheet of an attached photo.
    static let editCompression = "slider.horizontal.3"

    /// Disclosure chevron used by collapsible sections (rotated 180° when expanded).
    static let disclosure = "chevron.down"

    /// Clears a field or a result.
    static let clear = "xmark.circle.fill"

    /// Contacts: a person in the list, and the actions for one.
    static let contact = "person.crop.circle"
    static let more = "ellipsis"

    /// Toolbar buttons of a sheet: dismiss and confirm.
    static let close = "xmark"
    static let confirm = "checkmark"
}
