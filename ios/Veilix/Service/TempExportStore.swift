//
//  TempExportStore.swift
//  Veilix
//
//  Short-lived files handed to the share sheet. Decrypted attachments pass
//  through here, so they get full file protection and their own subfolder (no
//  collisions between exports), and anything left behind when the app was
//  killed mid-share is removed on the next launch.
//

import Foundation

nonisolated enum TempExportStore {
    private static var root: URL {
        URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("veilix-exports", isDirectory: true)
    }

    /// A file name like a camera's. The file leaves the device and its name
    /// travels with it, so it mustn't announce what made the image.
    static func neutralFileName(extension fileExtension: String) -> String {
        "IMG_\(Int.random(in: 1000...9999)).\(fileExtension)"
    }

    /// `fileName` must already be a single path component — see
    /// `PayloadEnvelope.sanitizedFileName`.
    static func write(_ data: Data, fileName: String) throws -> URL {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(fileName)
        try data.write(to: target, options: [.atomic, .completeFileProtection])
        return target
    }

    /// Same as `write`, for a file that is already on disk.
    static func copy(_ source: URL, fileName: String) throws -> URL {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: target)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
        return target
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }
}
