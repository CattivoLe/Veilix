//
//  Release21Tests.swift
//  VeilixTests
//
//  Added in 2.1: the wrong-password delay kept out of backups, the rating
//  request, and the two-column layout.
//

import XCTest
@testable import Veilix

final class Release21Tests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Back-off

    func testDelayGrowsWithFailures() {
        var backoff = DecodeBackoff()
        var delays: [TimeInterval] = []
        for _ in 1...6 {
            backoff.recordFailure(imageID: "a", now: start)
            delays.append(backoff.lockedUntil?.timeIntervalSince(start) ?? 0)
        }
        XCTAssertEqual(delays, [0, 0, 30, 60, 600, 600])
    }

    func testLockIsOnlyForItsImage() {
        var backoff = DecodeBackoff()
        for _ in 1...3 { backoff.recordFailure(imageID: "a", now: start) }
        XCTAssertNotNil(backoff.lockedUntil(for: "a"))
        XCTAssertNil(backoff.lockedUntil(for: "b"))
        XCTAssertNil(backoff.lockedUntil(for: nil))

        backoff.recordFailure(imageID: "b", now: start)
        XCTAssertEqual(backoff.failures, 1)
    }

    func testOldFailuresAreForgotten() {
        var backoff = DecodeBackoff()
        for _ in 1...4 { backoff.recordFailure(imageID: "a", now: start) }
        backoff.forgetExpired(now: start.addingTimeInterval(DecodeBackoff.window - 1))
        XCTAssertEqual(backoff.failures, 4)
        backoff.forgetExpired(now: start.addingTimeInterval(DecodeBackoff.window + 1))
        XCTAssertEqual(backoff, DecodeBackoff())
    }

    @MainActor
    func testBackoffSurvivesRelaunchOutsideBackups() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let store = DecodeBackoffStore(folder: folder)
        for _ in 1...3 { store.state.recordFailure(imageID: "a", now: start) }
        XCTAssertEqual(DecodeBackoffStore(folder: folder).state, store.state)
        let values = try URL(fileURLWithPath: folder.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)

        // The right password leaves no trace of the image.
        store.state = DecodeBackoff()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    @MainActor
    func testLegacyBackoffIsRemovedFromDefaults() throws {
        let defaults = try makeDefaults()
        for key in AppStorageKeys.legacyDecodeBackoff { defaults.set("x", forKey: key) }
        DecodeBackoffStore.removeLegacy(from: defaults)
        for key in AppStorageKeys.legacyDecodeBackoff { XCTAssertNil(defaults.object(forKey: key)) }
    }

    // MARK: - Rating request

    func testReviewIsAskedOncePerVersion() throws {
        let defaults = try makeDefaults()
        let request = ReviewRequest(defaults: defaults, version: "2.1")
        for _ in 1..<ReviewRequest.successesNeeded {
            request.recordSuccess()
            XCTAssertFalse(request.takeIfDue())
        }
        request.recordSuccess()
        XCTAssertTrue(request.takeIfDue())

        for _ in 1...10 { request.recordSuccess() }
        XCTAssertFalse(request.takeIfDue())
        XCTAssertEqual(defaults.integer(forKey: AppStorageKeys.reviewSuccesses), 0)

        let next = ReviewRequest(defaults: defaults, version: "2.2")
        XCTAssertFalse(next.takeIfDue())
        for _ in 1...ReviewRequest.successesNeeded { next.recordSuccess() }
        XCTAssertTrue(next.takeIfDue())
    }

    // MARK: - Layout

    func testTwoColumnsOnlyInWideWindows() {
        XCTAssertTrue(DS.Size.fitsTwoColumns(CGSize(width: 869, height: 650)), "opened iPhone Duo")
        XCTAssertTrue(DS.Size.fitsTwoColumns(CGSize(width: 1376, height: 1000)), "iPad landscape")
        XCTAssertFalse(DS.Size.fitsTwoColumns(CGSize(width: 1032, height: 1330)), "iPad portrait")
        XCTAssertFalse(DS.Size.fitsTwoColumns(CGSize(width: 402, height: 780)), "iPhone")
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "Release21Tests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }
}
