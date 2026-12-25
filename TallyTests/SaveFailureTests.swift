import XCTest
@testable import Tally

/// Failed ordinary writes stay visible until one succeeds, Retry writes, the daily copy is also made
/// when the app is opened again, and demo runs have a file of their own (#48, #63).
@MainActor
final class SaveFailureTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("failure-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: []))
        store = Store(file: file)
    }

    override func tearDown() async throws {
        store = nil
        try? FileManager.default.removeItem(at: dir)
    }

    /// Changes something and waits until its write has reported.
    private func save(goal: Int) async throws {
        store.settings.weeklyGoal = goal
        store.flushSave()
        try await Task.sleep(for: .milliseconds(50))
    }

    private func goalOnDisk() -> Int? {
        guard case .loaded(let s) = file.load() else { return nil }
        return s.settings.weeklyGoal
    }

    func testEveryFailureIsVisibleUntilAWriteSucceeds() async throws {
        store.failWrites = 2
        try await save(goal: 5)
        XCTAssertTrue(store.notSaved)
        XCTAssertNotNil(store.storageProblem)
        store.storageProblem = nil

        try await save(goal: 6)
        XCTAssertTrue(store.notSaved, "the second one is visible too")
        XCTAssertNil(store.storageProblem, "without another alert")

        try await save(goal: 7)
        XCTAssertFalse(store.notSaved, "an ordinary write clears it")
        XCTAssertEqual(goalOnDisk(), 7)

        store.failWrites = 1
        try await save(goal: 4)
        XCTAssertTrue(store.notSaved)
        XCTAssertNotNil(store.storageProblem, "a new failure is told again")
    }

    func testRetryReallyWrites() async throws {
        // No folder: real failures. The daily copy made on opening must be done, or it writes into the folder
        // while it goes.
        Store.writer.sync {}
        try FileManager.default.removeItem(at: dir)
        try await save(goal: 5)
        XCTAssertTrue(store.notSaved)
        store.storageProblem = nil
        await store.retrySave()
        XCTAssertTrue(store.notSaved)
        XCTAssertNotNil(store.storageProblem, "Retry says that it failed again")

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        await store.retrySave()
        XCTAssertFalse(store.notSaved)
        XCTAssertFalse(store.retrying)
        XCTAssertEqual(goalOnDisk(), 5)
    }

    func testADiskFirstChangeClearsItToo() async throws {
        store.failWrites = 1
        try await save(goal: 5)
        let ok = await store.changeSettings { $0.restSeconds = 60 }
        XCTAssertTrue(ok)
        XCTAssertFalse(store.notSaved)
        XCTAssertEqual(goalOnDisk(), 5)
    }

    /// The two items behind the dots of the summary: on disk before they count.
    func testSummaryActionsWriteFirst() async throws {
        let w = Workout(name: "Upper Body", start: .now, exercises: [ExerciseEntry(name: "Squat", sets: [SetEntry(reps: 5, done: true)])])
        let added = await store.changeFinished { $0.append(w) }
        XCTAssertTrue(added)

        store.failCommits = 1
        let none = await store.addTemplate(from: w)
        XCTAssertNil(none)
        XCTAssertTrue(store.templates.isEmpty)
        let t = await store.addTemplate(from: w)
        XCTAssertEqual(t?.name, "Upper Body")

        store.failCommits = 1
        let failed = await store.removeWorkout(w.id)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.finished.count, 1)
        let ok = await store.removeWorkout(w.id)
        XCTAssertTrue(ok)
        guard case .loaded(let s) = file.load() else { return XCTFail("expected .loaded") }
        XCTAssertTrue(s.finished.isEmpty)
        XCTAssertEqual(s.templates.count, 1)
    }

    func testOpeningTheAppAgainMakesTheDailyCopy() throws {
        store.flushSave()
        XCTAssertEqual(try file.backups().count, 1, "at launch")
        // As on the next day: there is none for today yet.
        try FileManager.default.removeItem(at: file.backupsDirectory)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        store.flushSave()
        XCTAssertEqual(try file.backups().count, 1)
    }

    func testAMissingFileIsNotFilledWithMadeUpWorkouts() throws {
        Store.writer.sync {}  // The daily copy made on opening.
        try FileManager.default.removeItem(at: file.url)
        try FileManager.default.removeItem(at: file.backupsDirectory)
        XCTAssertTrue(Store(file: file).finished.isEmpty)
    }

    func testAnyFlagOfOursMeansADemoFile() {
        for flag in ["-noSeed", "-demoData", "-atlas", "-addSampleData", "-tab", "-somethingNew"] {
            XCTAssertTrue(SaveFile.isDemo(["Tally", flag, "x"]), flag)
        }
        XCTAssertFalse(SaveFile.isDemo(["Tally"]))
        XCTAssertFalse(SaveFile.isDemo(["Tally", "-AppleLanguages", "(en)", "-NSDoubleLocalizedStrings", "YES", "-1"]))
        XCTAssertFalse(SaveFile.isDemo(["-noSeed"]), "the first one is the app itself")
    }
}
