import XCTest
@testable import Again

/// The phone holds files under the names from before the rename to Again (`Again/LegacyNames.swift`).
/// The names are written out here, so that a change to them in the app fails these tests.
@MainActor
final class LegacyNamesTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private let fm = FileManager.default
    private let garbage = Data(#"{"finished":[{"name":"no start"}]"#.utf8)

    override func setUp() async throws {
        dir = fm.temporaryDirectory.appendingPathComponent("legacy-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
    }

    override func tearDown() async throws {
        Store.writer.sync {}
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        try? fm.removeItem(at: dir)
    }

    private func path(_ name: String) -> URL { dir.appendingPathComponent(name) }
    private func exists(_ name: String) -> Bool { fm.fileExists(atPath: path(name).path) }
    private func read(_ name: String) throws -> Data { try Data(contentsOf: path(name)) }

    private func data(_ template: String) throws -> Data {
        try JSONEncoder().encode(Store.Snapshot(finished: [], active: nil, settings: Settings(),
                                                templates: [Template(name: template)], customExercises: []))
    }

    private func put(_ template: String, _ name: String) throws {
        try fm.createDirectory(at: path(name).deletingLastPathComponent(), withIntermediateDirectories: true)
        try data(template).write(to: path(name))
    }

    /// A launch, with the daily copy it makes done.
    private func launch() -> Store {
        let store = Store(file: file)
        Store.writer.sync {}
        return store
    }

    private func saveTemplate(_ name: String, in store: Store) {
        store.templates = [Template(name: name)]
        store.flushSave()
    }

    func testFreshInstall() throws {
        let store = launch()
        XCTAssertNil(store.recovery)
        XCTAssertTrue(store.templates.isEmpty)
        saveTemplate("First", in: store)
        XCTAssertTrue(exists("again.json"))
        XCTAssertFalse(exists("tally.json"))
    }

    func testOldFileIsRenamedByteForByte() throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "v1-2026-12", withExtension: "json"))
        let bytes = try Data(contentsOf: fixture)
        try bytes.write(to: path("tally.json"))
        let store = launch()
        XCTAssertNil(store.recovery)
        XCTAssertFalse(store.finished.isEmpty)
        XCTAssertEqual(try read("again.json"), bytes)
        XCTAssertFalse(exists("tally.json"))
    }

    func testWithBothFilesTheNewOneIsUsedAndTheOldOneLeftAlone() throws {
        try put("Old", "tally.json")
        try put("New", "again.json")
        let old = try read("tally.json")
        let store = launch()
        XCTAssertEqual(store.templates.map(\.name), ["New"])
        saveTemplate("Later", in: store)
        XCTAssertEqual(launch().templates.map(\.name), ["Later"])
        XCTAssertEqual(try read("tally.json"), old)
    }

    /// A folder that can't be changed: the rename really fails.
    func testFailedRenameKeepsUsingTheOldFile() throws {
        try put("Old", "tally.json")
        let old = try read("tally.json")
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        let store = launch()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.templates.map(\.name), ["Old"])
        XCTAssertEqual(try read("tally.json"), old)
        XCTAssertFalse(exists("again.json"))

        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        saveTemplate("Written to the old file", in: store)
        XCTAssertFalse(exists("again.json"), "no second file in this run")
        let written = try read("tally.json")
        XCTAssertNotEqual(written, old)

        XCTAssertEqual(launch().templates.map(\.name), ["Written to the old file"])
        XCTAssertEqual(try read("again.json"), written)
        XCTAssertFalse(exists("tally.json"))
    }

    func testDamagedOldFileIsKeptAndToldAbout() throws {
        try garbage.write(to: path("tally.json"))
        let store = launch()
        guard case .damaged(let kept?) = store.recovery else { return XCTFail("expected damaged") }
        XCTAssertTrue(kept.lastPathComponent.hasPrefix("again-unreadable-"))
        XCTAssertEqual(try Data(contentsOf: kept), garbage)
        XCTAssertFalse(exists("again.json"))
        XCTAssertFalse(exists("tally.json"))
        XCTAssertNotNil(launch().recovery, "also at the next launch")
    }

    func testFileSetAsideUnderTheOldNameIsStillFound() throws {
        let name = "tally-unreadable-2026-01-01T000000Z.json"
        try garbage.write(to: path(name))
        let store = launch()
        guard case .damaged(let kept?) = store.recovery else { return XCTFail("not an empty app") }
        XCTAssertEqual(kept.lastPathComponent, name)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(store.originalFile)), garbage)

        try data("Repaired").write(to: kept)
        store.reload()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.templates.map(\.name), ["Repaired"])
        XCTAssertTrue(exists("again.json"))
    }

    func testNewestSetAsideFileGoesByDate() throws {
        try garbage.write(to: path("again-unreadable-2026-01-01T000000Z.json"))
        try garbage.write(to: path("tally-unreadable-2026-02-01T000000Z.json"))
        XCTAssertEqual(file.setAside()?.lastPathComponent, "tally-unreadable-2026-02-01T000000Z.json")
    }

    /// `again.json` was damaged while an old file lies next to it: the old one must not take its place.
    func testDamagedNewFileIsNotReplacedByTheOldOne() throws {
        try put("Stale", "tally.json")
        let old = try read("tally.json")
        try garbage.write(to: path("again.json"))
        XCTAssertNotNil(launch().recovery)
        let store = launch()
        guard case .damaged(let kept?) = store.recovery else { return XCTFail("expected damaged") }
        XCTAssertTrue(store.templates.isEmpty)
        XCTAssertEqual(try Data(contentsOf: kept), garbage)
        store.startEmpty()
        saveTemplate("Fresh", in: store)
        XCTAssertEqual(try read("tally.json"), old)
        XCTAssertEqual(launch().templates.map(\.name), ["Fresh"])
    }

    func testBackupsUnderBothNamesGoByDate() throws {
        for name in ["again-2026-01-02", "tally-2026-01-09", "tally-2026-01-01", "again-2026-01-10"] {
            try put(name, "Backups/\(name).json")
        }
        XCTAssertEqual(try file.backups().map(\.lastPathComponent),
                       ["again-2026-01-10.json", "tally-2026-01-09.json", "again-2026-01-02.json", "tally-2026-01-01.json"])
    }

    func testPruningGoesByDate() throws {
        try put("Now", "again.json")
        for day in 1...4 { try put("old", "Backups/tally-2026-01-0\(day).json") }
        for day in 5...7 { try put("new", "Backups/again-2026-01-0\(day).json") }
        try file.backUpIfNeeded(now: Date(timeIntervalSince1970: 1_768_478_400)) // 2026-01-15, noon UTC
        XCTAssertEqual(try file.backups().map(\.lastPathComponent),
                       ["again-2026-01-15.json", "again-2026-01-07.json", "again-2026-01-06.json",
                        "again-2026-01-05.json", "tally-2026-01-04.json", "tally-2026-01-03.json",
                        "tally-2026-01-02.json"])
    }

    func testTodaysCopyUnderTheOldNameCounts() throws {
        try put("Now", "again.json")
        try put("Morning", "Backups/tally-2026-01-15.json")
        try file.backUpIfNeeded(now: Date(timeIntervalSince1970: 1_768_478_400))
        XCTAssertEqual(try file.backups().map(\.lastPathComponent), ["tally-2026-01-15.json"])
    }

    func testSecondLaunchChangesNothing() throws {
        try put("Old", "tally.json")
        _ = launch()
        let bytes = try read("again.json")
        let files = try fm.subpathsOfDirectory(atPath: dir.path).sorted()
        _ = launch()
        XCTAssertEqual(try read("again.json"), bytes)
        XCTAssertEqual(try fm.subpathsOfDirectory(atPath: dir.path).sorted(), files)
    }

    /// The save file is renamed; copies and files set aside keep their old names.
    func testLaunchAfterAnInterruptedCarryOver() throws {
        try put("Carried", "again.json")
        try put("Copy", "Backups/tally-2026-01-01.json")
        try garbage.write(to: path("tally-unreadable-2026-01-01T000000Z.json"))
        let store = launch()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.templates.map(\.name), ["Carried"])
        XCTAssertTrue(try file.backups().contains { $0.lastPathComponent == "tally-2026-01-01.json" })
        XCTAssertTrue(exists("tally-unreadable-2026-01-01T000000Z.json"))
    }

    func testStoppingARestAlsoCancelsTheOldReminder() {
        XCTAssertEqual(RestTimer.reminderIDs, ["again.rest", "tally.rest"])
    }

    /// Stored settings are found by these, so the rename must not touch them.
    func testSettingKeyIsUnchanged() {
        XCTAssertEqual(DamagedSheet.toldKey, "damagedWorkoutsTold")
    }
}
