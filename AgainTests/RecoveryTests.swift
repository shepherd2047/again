import XCTest
@testable import Again

/// A save file that can't be opened is never written over, and nothing is written until it opens or
/// the user starts empty next to it (design E12, S16). Uses its own folder.
@MainActor
final class RecoveryTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private let garbage = Data(#"{"finished":[{"name":"no start"}]"#.utf8)

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("recovery-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func write(_ name: String) throws {
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(),
                                      templates: [Template(name: name)], customExercises: []))
    }

    func testUnreadableFileIsKeptAndRetryReadsIt() throws {
        // A directory where the file should be: it exists, but reading it fails.
        try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)
        let store = Store(file: file)
        XCTAssertEqual(store.recovery, .unreadable)
        XCTAssertNil(store.originalFile, "nothing to share while it can't be read")
        store.templates = [Template(name: "Typed meanwhile")]
        store.flushSave()
        store.reload()
        XCTAssertEqual(store.recovery, .unreadable)
        store.startEmpty()
        XCTAssertEqual(store.recovery, .unreadable, "only a damaged file can be left behind")

        try FileManager.default.removeItem(at: file.url)
        try write("Saved")
        store.reload()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.templates.map(\.name), ["Saved"])
    }

    func testDamagedFileSurvivesRetryAndRelaunch() throws {
        try garbage.write(to: file.url)
        let store = Store(file: file)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(store.originalFile)), garbage)
        store.reload()
        XCTAssertNotNil(store.recovery)
        store.templates = [Template(name: "Typed meanwhile")]
        store.flushSave()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path), "nothing is written before the user chose")

        // Killed without an answer: the next launch asks again.
        let next = Store(file: file)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(next.originalFile)), garbage)
    }

    func testRetryReadsADamagedFileThatWasRepaired() throws {
        try garbage.write(to: file.url)
        let store = Store(file: file)
        let kept = try XCTUnwrap(store.originalFile)
        try write("Repaired")
        try FileManager.default.removeItem(at: kept)
        try FileManager.default.moveItem(at: file.url, to: kept)
        store.reload()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.templates.map(\.name), ["Repaired"])
    }

    func testStartingEmptyKeepsTheDamagedFile() throws {
        try garbage.write(to: file.url)
        let store = Store(file: file)
        let kept = try XCTUnwrap(store.originalFile)
        store.startEmpty()
        XCTAssertNil(store.recovery)
        XCTAssertEqual(try Data(contentsOf: kept), garbage)
        guard case .loaded(let snap) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertTrue(snap.finished.isEmpty)
        XCTAssertNil(Store(file: file).recovery, "answered: the next launch is a normal one")
    }
}
