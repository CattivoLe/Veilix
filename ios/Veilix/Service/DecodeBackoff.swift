//
//  DecodeBackoff.swift
//  Veilix
//
//  Growing delay after wrong passwords. It slows down guessing on this device
//  only: anyone who has the image can attack it elsewhere, so the real
//  protection against brute force is the key derivation. It therefore applies
//  per image and forgets old failures rather than locking the user out of
//  everything.
//

import Combine
import Foundation

nonisolated struct DecodeBackoff: Codable, Equatable {
    /// Failures older than this no longer count.
    static let window: TimeInterval = 60 * 60

    /// Delay by failure count: two typos are forgiven, then 30 s, 1 min, and
    /// 10 min from the fifth on.
    private static let delays: [TimeInterval] = [0, 0, 0, 30, 60, 600]

    private(set) var failures = 0
    private(set) var lockedUntil: Date?
    private(set) var lastFailure: Date?
    /// Header salt of the image the counter belongs to.
    private(set) var imageID = ""

    /// The deadline for `imageID`, if the lock is about that image.
    func lockedUntil(for imageID: String?) -> Date? {
        imageID == self.imageID ? lockedUntil : nil
    }

    mutating func recordFailure(imageID: String, now: Date = Date()) {
        forgetExpired(now: now)
        if imageID != self.imageID {
            failures = 0
            self.imageID = imageID
        }
        lastFailure = now
        failures += 1
        let delay = Self.delays[min(failures, Self.delays.count - 1)]
        lockedUntil = delay > 0 ? now.addingTimeInterval(delay) : nil
    }

    mutating func forgetExpired(now: Date = Date()) {
        guard let lastFailure, now.timeIntervalSince(lastFailure) > Self.window else { return }
        if let lockedUntil, lockedUntil >= now { return }
        self = DecodeBackoff()
    }

    mutating func unlock() {
        lockedUntil = nil
    }
}

/// Keeps the back-off across launches, so force-quitting doesn't reset it. The
/// file stays on this device: `imageID` tells which image was opened here, and
/// that has no place in a backup.
@MainActor
final class DecodeBackoffStore: ObservableObject {
    static let shared = DecodeBackoffStore()

    @Published var state: DecodeBackoff {
        didSet { if state != oldValue { save() } }
    }

    private let folder: URL
    private var file: URL { folder.appendingPathComponent("decode-backoff.json") }

    init(folder: URL = URL.applicationSupportDirectory.appendingPathComponent("this-device-only", isDirectory: true)) {
        self.folder = folder
        let file = folder.appendingPathComponent("decode-backoff.json")
        state = (try? Data(contentsOf: file))
            .flatMap { try? JSONDecoder().decode(DecodeBackoff.self, from: $0) } ?? DecodeBackoff()
    }

    // An isolated deinit crashes on some systems when the last reference goes
    // away outside a task ("pointer being freed was not allocated").
    nonisolated deinit { }

    static func removeLegacy(from defaults: UserDefaults = .standard) {
        AppStorageKeys.legacyDecodeBackoff.forEach(defaults.removeObject(forKey:))
    }

    private func save() {
        guard state != DecodeBackoff() else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // On the folder, because an atomic write replaces the file and
            // would lose the flag.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = folder
            try folder.setResourceValues(values)
            try JSONEncoder().encode(state).write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            // The lock still holds until the app quits.
        }
    }
}
