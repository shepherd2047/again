import XCTest
@testable import Tally

/// Reading the save file safely: versions, files from newer builds, unreadable and corrupt
/// files, and daily backups (#46, #48, #55). Uses a temporary directory, never the app's file.
final class SaveFileVersionTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("savefile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json")))
    }

    func testMissingFile() {
        guard case .missing = file.load() else { return XCTFail("expected .missing") }
    }

    /// Files written before versioning read as version 0 and are written back as the current version.
    func testVersionZeroFileLoadsAndIsUpgradedOnWrite() throws {
        try fixture("v0-main-2026-12").write(to: file.url)
        guard case .loaded(let snap) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertEqual(snap.schemaVersion, 0)
        XCTAssertEqual(snap.finished.count, 1)

        let fresh = Store.Snapshot(finished: snap.finished, active: snap.active, settings: snap.settings,
                                   templates: snap.templates, customExercises: snap.customExercises)
        try file.write(fresh)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        XCTAssertEqual(obj["schemaVersion"] as? Int, SaveFile.currentVersion)
        guard case .loaded(let again) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertEqual(again.finished, snap.finished)
        XCTAssertEqual(again.schemaVersion, SaveFile.currentVersion)
    }

    /// Version 1 has neither `skipped` nor `live`; both read as nil and the history is untouched.
    func testVersionOneFileLoads() throws {
        try fixture("v1-2026-12").write(to: file.url)
        guard case .loaded(let snap) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertEqual(snap.schemaVersion, 1)
        XCTAssertNil(snap.live)
        XCTAssertEqual(snap.finished.count, 1)
        XCTAssertNil(snap.finished.first?.exercises.first?.sets.first?.skipped)
        XCTAssertEqual(snap.active?.name, "Push day")
    }

    /// A file from a newer build is shown but left byte for byte as it was.
    func testNewerFileIsReadOnly() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("v0-main-2026-12")) as? [String: Any])
        json["schemaVersion"] = SaveFile.currentVersion + 1
        json["somethingNew"] = ["kept": true]
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: file.url)
        guard case .newer(let snap, let version) = file.load() else { return XCTFail("expected .newer") }
        XCTAssertEqual(version, SaveFile.currentVersion + 1)
        XCTAssertEqual(snap?.finished.count, 1)
        XCTAssertEqual(try Data(contentsOf: file.url), data)
    }

    /// Finishing says why it can't be saved instead of failing again and again.
    @MainActor
    func testReadOnlyRunSaysWhy() async throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("v0-main-2026-12")) as? [String: Any])
        json["schemaVersion"] = SaveFile.currentVersion + 1
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: file.url)
        let store = Store(file: file)
        XCTAssertNotNil(store.readOnlyReason)
        let saved = await store.finish()
        XCTAssertNil(saved)
        XCTAssertNotNil(store.active)
        store.flushSave()
        XCTAssertEqual(try Data(contentsOf: file.url), data)

        try fixture("v0-main-2026-12").write(to: file.url)
        XCTAssertNil(Store(file: file).readOnlyReason)
    }

    /// A read error leaves the file where it is (it is probably fine).
    func testUnreadableFileIsLeftInPlace() throws {
        // A directory where the file should be: it exists, but reading it fails.
        try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)
        guard case .unreadable = file.load() else { return XCTFail("expected .unreadable") }
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.url.path, isDirectory: &isDir))
        XCTAssertTrue(isDir.boolValue)
    }

    /// Only a file that was read but can't be decoded is moved aside, byte for byte.
    func testCorruptFileIsMovedAside() throws {
        let garbage = Data(#"{"finished":[{"name":"no start"}]"#.utf8)
        try garbage.write(to: file.url)
        guard case .corrupt(_, let movedTo) = file.load() else { return XCTFail("expected .corrupt") }
        let aside = try XCTUnwrap(movedTo)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        XCTAssertEqual(try Data(contentsOf: aside), garbage)
    }

    /// Every build wrote `finished`, empty or not. Without it the file is damaged, not an empty history.
    func testFileWithoutHistoryIsSetAside() throws {
        let data = Data(#"{"settings":{},"templates":[]}"#.utf8)
        try data.write(to: file.url)
        guard case .corrupt(_, let movedTo) = file.load() else { return XCTFail("expected .corrupt") }
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(movedTo)), data)

        try Data(#"{"finished":[]}"#.utf8).write(to: file.url)
        guard case .loaded(let snap) = file.load() else { return XCTFail("an empty history is fine") }
        XCTAssertTrue(snap.finished.isEmpty)
    }

    func testBackupsOncePerDayKeepingSeven() throws {
        let day: TimeInterval = 86_400
        let start = Date(timeIntervalSinceReferenceDate: 786_898_800)
        for i in 0..<10 {
            try Data("{\"day\":\(i)}".utf8).write(to: file.url)
            try file.backUpIfNeeded(now: start.addingTimeInterval(Double(i) * day))
            // A second save the same day does not replace that day's copy.
            try Data("{\"day\":\(i),\"later\":true}".utf8).write(to: file.url)
            try file.backUpIfNeeded(now: start.addingTimeInterval(Double(i) * day + 3600))
        }
        let backups = try file.backups()
        XCTAssertEqual(backups.count, SaveFile.backupsKept)
        XCTAssertEqual(try String(contentsOf: backups[0], encoding: .utf8), "{\"day\":9}")
        XCTAssertEqual(try String(contentsOf: backups[6], encoding: .utf8), "{\"day\":3}")
    }

    func testLargeHistoryWriteAndLoad() throws {
        let history = SyntheticHistory.make()
        try file.write(Store.Snapshot(finished: history, active: nil, settings: Settings(), templates: [], customExercises: []))
        guard case .loaded(let snap) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertEqual(snap.finished, history)
        XCTAssertEqual(snap.schemaVersion, SaveFile.currentVersion)
    }
}
