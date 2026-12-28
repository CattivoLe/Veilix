//
//  AudioNoteTests.swift
//  VeilixTests
//
//  Voice notes: recognizing them by structure, packing a recording, the
//  length budget, Pro access and the full hide-and-extract cycle.
//

import AVFoundation
import XCTest
@testable import Veilix

final class AudioNoteTests: XCTestCase {

    // MARK: - Helpers

    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "m4a"), "Missing fixture \(name).m4a")
        return try Data(contentsOf: url)
    }

    /// A box with a 32-bit size.
    private func box(_ type: String, _ payload: [UInt8] = []) -> [UInt8] {
        let size = UInt32(payload.count + 8)
        return [UInt8(size >> 24), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF)]
            + Array(type.utf8) + payload
    }

    private func box(_ type: String, children: [[UInt8]]) -> [UInt8] {
        box(type, children.flatMap { $0 })
    }

    /// Full `hdlr` box with the given handler type.
    private func handler(_ type: String) -> [UInt8] {
        box("hdlr", [0, 0, 0, 0] + [0, 0, 0, 0] + Array(type.utf8) + [UInt8](repeating: 0, count: 12) + [0])
    }

    private func track(_ handlerType: String) -> [UInt8] {
        box("trak", children: [box("mdia", children: [handler(handlerType)])])
    }

    private func movie(tracks: [String], brand: String = "mp42") -> Data {
        let ftyp = box("ftyp", Array(brand.utf8) + [0, 0, 0, 0] + Array("isom".utf8))
        let moov = box("moov", children: tracks.map(track))
        return Data(ftyp + moov + box("mdat", [1, 2, 3, 4]))
    }

    /// Writes `seconds` of tone with the recorder's own settings, the way
    /// AVAudioRecorder encodes, and returns the raw file.
    private func recordedTone(seconds: Double) throws -> Data {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: VoiceNoteBudget.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: VoiceNoteBudget.bitRate,
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let frames = AVAudioFrameCount(seconds * Double(VoiceNoteBudget.sampleRate))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
            buffer.frameLength = frames
            let samples = try XCTUnwrap(buffer.floatChannelData?[0])
            var seed: UInt32 = 1
            for i in 0..<Int(frames) {
                // Tone plus noise, so the encoder has something to spend bits on.
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = Float(seed >> 8) / Float(1 << 24) - 0.5
                samples[i] = 0.3 * sinf(Float(i) * 2 * .pi * 440 / Float(VoiceNoteBudget.sampleRate)) + 0.2 * noise
            }
            try file.write(from: buffer)
        }
        return try Data(contentsOf: url)
    }

    private func topLevelTypes(_ data: Data) -> [String] {
        var budget = MP4BoxReader.maxBoxes
        return MP4BoxReader.boxes(in: [UInt8](data), range: 0..<data.count, budget: &budget)?.map(\.type) ?? []
    }

    private func playableDuration(_ data: Data) -> TimeInterval? {
        (try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.m4a.rawValue))?.duration
    }

    // MARK: - Recognition (AC-6, AC-10)

    func testRecognizesBothPlatformsRecordings() throws {
        XCTAssertTrue(AudioNoteFormat.isAudioNote(try fixture("voice-ios")))
        XCTAssertTrue(AudioNoteFormat.isAudioNote(try recordedTone(seconds: 1)))
    }

    func testRecognizesAndroidRecording() throws {
        let bundle = Bundle(for: Self.self)
        guard bundle.url(forResource: "voice-android", withExtension: "m4a") != nil else {
            throw XCTSkip("Android fixture not added yet")
        }
        let android = try fixture("voice-android")
        XCTAssertTrue(AudioNoteFormat.isAudioNote(android))
        let packed = AudioNoteCompactor.compact(android)
        XCTAssertTrue(AudioNoteFormat.isAudioNote(packed))
        XCTAssertLessThanOrEqual(packed.count, android.count)
        let original = try XCTUnwrap(playableDuration(android))
        XCTAssertEqual(try XCTUnwrap(playableDuration(packed)), original, accuracy: 0.1)
    }

    func testRecognizesSyntheticSoundOnlyMovie() {
        XCTAssertTrue(AudioNoteFormat.isAudioNote(movie(tracks: ["soun"])))
        XCTAssertTrue(AudioNoteFormat.isAudioNote(movie(tracks: ["soun", "soun"], brand: "M4A ")))
    }

    func testRejectsVideoAndOtherFiles() {
        XCTAssertFalse(AudioNoteFormat.isAudioNote(movie(tracks: ["soun", "vide"])))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(movie(tracks: ["vide"])))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(movie(tracks: [])))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data()))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data([0, 0, 0, 8, 0x66, 0x74, 0x79])))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 0, count: 64))))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data("%PDF-1.7\n%âãÏÓ\n1 0 obj".utf8)))
    }

    func testRejectsBrokenSizesWithoutCrashing() {
        let good = [UInt8](movie(tracks: ["soun"]))

        var tooLong = good
        tooLong[3] = 0xFF // ftyp claims more than there is
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data(tooLong)))

        var truncated = good
        truncated.removeLast(3)
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data(truncated)))

        // A zero size inside moov swallows the rest of moov: still no handler.
        let zeroInside = box("ftyp", Array("mp42".utf8)) + box("moov", [0, 0, 0, 0] + Array("trak".utf8))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data(zeroInside)))

        // Size below the header.
        let tiny = box("ftyp", Array("mp42".utf8)) + [0, 0, 0, 4] + Array("moov".utf8)
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data(tiny)))

        // 64-bit size larger than the data.
        let huge = box("ftyp", Array("mp42".utf8)) + [0, 0, 0, 1] + Array("moov".utf8) + [0xFF, 0, 0, 0, 0, 0, 0, 0]
        XCTAssertFalse(AudioNoteFormat.isAudioNote(Data(huge)))
    }

    func testAcceptsLargeSizeBox() {
        let ftyp = box("ftyp", Array("mp42".utf8))
        let moovPayload = track("soun")
        let size = UInt64(16 + moovPayload.count)
        let largeMoov: [UInt8] = [0, 0, 0, 1] + Array("moov".utf8)
            + (0..<8).map { UInt8(truncatingIfNeeded: size >> UInt64(8 * (7 - $0))) } + moovPayload
        XCTAssertTrue(AudioNoteFormat.isAudioNote(Data(ftyp + largeMoov)))
    }

    func testBoxFloodIsCapped() {
        let ftyp = box("ftyp", Array("mp42".utf8))
        let flood = (0..<5_000).flatMap { _ in box("free") }
        let data = Data(ftyp + flood + box("moov", children: [track("soun")]))
        XCTAssertFalse(AudioNoteFormat.isAudioNote(data))
    }

    // MARK: - Packing (AC-6)

    func testPackingDropsPaddingAndTimestamps() throws {
        let raw = try fixture("voice-ios")
        XCTAssertTrue(topLevelTypes(raw).contains("free"))

        let packed = AudioNoteCompactor.compact(raw)
        XCTAssertEqual(topLevelTypes(packed), ["ftyp", "moov", "mdat"])
        XCTAssertGreaterThanOrEqual(raw.count - packed.count, 30_000)
        XCTAssertTrue(AudioNoteFormat.isAudioNote(packed))

        let bytes = [UInt8](packed)
        var budget = MP4BoxReader.maxBoxes
        let top = try XCTUnwrap(MP4BoxReader.boxes(in: bytes, range: 0..<bytes.count, budget: &budget))
        let moov = try XCTUnwrap(top.first { $0.type == "moov" })
        let children = try XCTUnwrap(MP4BoxReader.children(of: moov, in: bytes, budget: &budget))
        XCTAssertFalse(children.contains { $0.type == "udta" })
        let mvhd = try XCTUnwrap(children.first { $0.type == "mvhd" })
        let timesWidth = bytes[mvhd.payloadStart] == 1 ? 16 : 8
        XCTAssertEqual(Array(bytes[(mvhd.payloadStart + 4)..<(mvhd.payloadStart + 4 + timesWidth)]),
                       [UInt8](repeating: 0, count: timesWidth))

        let original = try XCTUnwrap(playableDuration(raw))
        XCTAssertEqual(try XCTUnwrap(playableDuration(packed)), original, accuracy: 0.1)
    }

    func testPackedRecordingPlaysAndStaysWithinBudget() throws {
        let seconds = 10.0
        let recording = try XCTUnwrap(VoiceRecorder.pack(try recordedTone(seconds: seconds)))
        XCTAssertEqual(recording.duration, seconds, accuracy: 0.2)
        XCTAssertEqual(topLevelTypes(recording.data), ["ftyp", "moov", "mdat"])
        XCTAssertLessThanOrEqual(
            recording.data.count,
            Int(seconds) * VoiceNoteBudget.bytesPerSecond + VoiceNoteBudget.reserve
        )
    }

    func testPackingLeavesUnsupportedLayoutsAlone() {
        // No mdat at all.
        let noData = Data(box("ftyp", Array("mp42".utf8)) + box("moov", children: [track("soun")]))
        XCTAssertEqual(AudioNoteCompactor.compact(noData), noData)

        // Two mdat boxes.
        let twoData = movie(tracks: ["soun"]) + Data(box("mdat", [9]))
        XCTAssertEqual(AudioNoteCompactor.compact(twoData), twoData)

        // A chunk offset that points outside mdat.
        let stco = box("stco", [0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0])
        let stbl = box("stbl", children: [stco])
        let trak = box("trak", children: [box("mdia", children: [handler("soun"), box("minf", children: [stbl])])])
        let outside = Data(box("ftyp", Array("mp42".utf8)) + box("moov", children: [trak]) + box("mdat", [1, 2]))
        XCTAssertEqual(AudioNoteCompactor.compact(outside), outside)

        let garbage = Data("not a movie".utf8)
        XCTAssertEqual(AudioNoteCompactor.compact(garbage), garbage)
    }

    func testPackingMovesChunkOffsetsWithTheData() throws {
        // moov after mdat, with padding in front: chunk 0 points at mdat byte 0.
        let ftyp = box("ftyp", Array("mp42".utf8))
        let free = box("free", [UInt8](repeating: 0, count: 100))
        let mdat = box("mdat", [0xAA, 0xBB, 0xCC])
        let dataStart = ftyp.count + free.count + 8
        let offset = UInt32(dataStart)
        let stco = box("stco", [0, 0, 0, 0, 0, 0, 0, 1,
                                UInt8(offset >> 24), UInt8(offset >> 16 & 0xFF), UInt8(offset >> 8 & 0xFF), UInt8(offset & 0xFF)])
        let trak = box("trak", children: [box("mdia", children: [handler("soun"), box("minf", children: [box("stbl", children: [stco])])])])
        let moov = box("moov", children: [trak, box("udta", [1, 2, 3])])
        let packed = [UInt8](AudioNoteCompactor.compact(Data(ftyp + free + mdat + moov)))

        var budget = MP4BoxReader.maxBoxes
        let top = try XCTUnwrap(MP4BoxReader.boxes(in: packed, range: 0..<packed.count, budget: &budget))
        XCTAssertEqual(top.map(\.type), ["ftyp", "moov", "mdat"])
        let newMdat = try XCTUnwrap(top.last)
        // The stco entry is the last 4 bytes of the stco box, inside moov.
        let moovBox = top[1]
        let stcoEntry = Int(MP4BoxReader.readUInt32(packed, at: moovBox.end - 4))
        XCTAssertEqual(stcoEntry, newMdat.payloadStart)
        XCTAssertEqual(packed[stcoEntry], 0xAA)
    }

    // MARK: - Budget (AC-4, AC-5)

    func testBudget() {
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 1_060_000, requiresPassword: true), 257)
        XCTAssertEqual(VoiceNoteBudget.quietSeconds(capacityBytes: 1_060_000, requiresPassword: true), 27)
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 265_000, requiresPassword: true), 63)
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 0, requiresPassword: true), 900)
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 100, requiresPassword: true), 0)
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 100, requiresPassword: false), 0)
        XCTAssertEqual(VoiceNoteBudget.maxSeconds(capacityBytes: 20_000_000, requiresPassword: false), 900)
        XCTAssertNil(VoiceNoteBudget.quietSeconds(capacityBytes: 1_060_000, requiresPassword: false))
        XCTAssertNil(VoiceNoteBudget.quietSeconds(capacityBytes: 0, requiresPassword: true))
        XCTAssertEqual(VoiceNoteBudget.quietSeconds(capacityBytes: 100, requiresPassword: true), 0)
        XCTAssertEqual(VoiceNoteBudget.overhead(requiresPassword: true), 27)
        XCTAssertEqual(VoiceNoteBudget.overhead(requiresPassword: false), 11)
    }

    func testDurationFormatting() {
        XCTAssertEqual(VoiceNoteBudget.formatted(5), "0:05")
        XCTAssertEqual(VoiceNoteBudget.formatted(257), "4:17")
        XCTAssertEqual(VoiceNoteBudget.formatted(900), "15:00")
        XCTAssertEqual(VoiceNoteBudget.formatted(59.9), "0:59")
        XCTAssertEqual(VoiceNoteBudget.formatted(-1), "0:00")
    }

    // MARK: - Pro access (AC-15)

    func testProAccess() {
        let cutoff = ProAccess.freeSince
        XCTAssertTrue(ProAccess.isUnlocked(hasPurchase: true, originalPurchaseDate: nil))
        XCTAssertTrue(ProAccess.isUnlocked(hasPurchase: true, originalPurchaseDate: cutoff.addingTimeInterval(86_400)))
        XCTAssertTrue(ProAccess.isUnlocked(hasPurchase: false, originalPurchaseDate: cutoff.addingTimeInterval(-1)))
        XCTAssertFalse(ProAccess.isUnlocked(hasPurchase: false, originalPurchaseDate: cutoff))
        XCTAssertFalse(ProAccess.isUnlocked(hasPurchase: false, originalPurchaseDate: cutoff.addingTimeInterval(1)))
        XCTAssertFalse(ProAccess.isUnlocked(hasPurchase: false, originalPurchaseDate: nil))
        XCTAssertEqual(ISO8601DateFormatter().string(from: cutoff), "2026-11-11T00:00:00Z")
    }

    // MARK: - Full cycle (AC-13)

    func testVoiceNoteSurvivesEmbedding() async throws {
        let note = try XCTUnwrap(VoiceRecorder.pack(try fixture("voice-ios"))).data
        let carrier = TestImages.photo(width: 512, height: 512)

        let embedded = try await SteganographyService.encode(
            payload: .file(name: VoiceNoteBudget.fileName, data: note),
            into: carrier,
            options: .testing(.aesGCM, .none, password: "pw")
        )
        let decoded = try await SteganographyService.decode(
            from: TestImages.throughPNG(embedded),
            password: "pw"
        )

        guard case .file(let name, let data) = decoded else {
            return XCTFail("Expected a file, got \(decoded)")
        }
        XCTAssertEqual(name, "voice.m4a")
        XCTAssertEqual(data, note)
        XCTAssertTrue(AudioNoteFormat.isAudioNote(data))
        let player = await AudioNotePlayer(data: data)
        XCTAssertNotNil(player)
    }

    func testNameDoesNotDecide() async throws {
        let note = try fixture("voice-ios")
        let pdfNamedVoice = Data("%PDF-1.7\n".utf8)
        XCTAssertFalse(AudioNoteFormat.isAudioNote(pdfNamedVoice))
        let player = await AudioNotePlayer(data: pdfNamedVoice)
        XCTAssertNil(player)
        XCTAssertTrue(AudioNoteFormat.isAudioNote(note))
    }
}

// MARK: - Purchase with the local StoreKit configuration (AC-15)

import StoreKit
import StoreKitTest

@MainActor
final class ProStoreTests: XCTestCase {
    func testPurchaseUnlocksAndRefundLocks() async throws {
        let session = try SKTestSession(configurationFileNamed: "Veilix")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }

        let direct = try await Product.products(for: [ProAccess.productID])
        XCTAssertEqual(direct.count, 1, "products: \(direct)")
        let store = ProStore()
        await store.loadProduct()
        let product = try XCTUnwrap(store.product)
        XCTAssertEqual(product.id, ProAccess.productID)
        XCTAssertFalse(store.isUnlocked)

        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.isUnlocked)

        let transaction = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == ProAccess.productID })
        try session.refundTransaction(identifier: transaction.identifier)
        // The refund reaches the entitlements asynchronously.
        for _ in 0..<20 where store.isUnlocked {
            try await Task.sleep(nanoseconds: 250_000_000)
            await store.refreshEntitlements()
        }
        // A refund takes the purchase away; only an original purchase of the
        // paid app could still unlock it.
        XCTAssertEqual(
            store.isUnlocked,
            ProAccess.isUnlocked(hasPurchase: false, originalPurchaseDate: store.originalPurchaseDate)
        )
        XCTAssertNil(store.originalPurchaseDate, "Asked for the app transaction without a reason")
    }
}
