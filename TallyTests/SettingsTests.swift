import XCTest
@testable import Tally

/// Settings are on disk before they count (S13), samples come and go without touching anything
/// else (S08, S09), and an export is a file of its own (S10-S12). Uses its own folder.
@MainActor
final class SettingsTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private var mine: Workout!
    private var live: Workout!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        mine = Workout(name: "Mine", start: .now.addingTimeInterval(-86_400), end: .now.addingTimeInterval(-84_000))
        mine.exercises = [ExerciseEntry(name: "Bench press", sets: [SetEntry(weightKg: 61.234567, reps: 5, done: true)])]
        live = Workout(name: "Live", start: .now)
        live.exercises = [ExerciseEntry(name: "Squat", sets: [SetEntry(weightKg: 100, reps: 5)])]
        try file.write(Store.Snapshot(finished: [mine], active: live, settings: Settings(),
                                      templates: [Template(name: "Own")], customExercises: []))
        store = Store(file: file)
    }

    override func tearDown() async throws {
        store = nil
        try? FileManager.default.removeItem(at: dir)
    }

    private func onDisk() throws -> Store.Snapshot {
        guard case .loaded(let s) = file.load() else { throw CocoaError(.fileReadUnknown) }
        return s
    }

    func testFailedSettingRollsBackAndRetryWorks() async throws {
        let edit: (inout Settings) -> Void = { $0.weeklyGoal = 5 }
        store.failCommits = 1
        let failed = await store.changeSettings(edit)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.settings.weeklyGoal, 3)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 3)
        let ok = await store.changeSettings(edit)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.settings.weeklyGoal, 5)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 5)
    }

    /// Data from a newer app: settings work for this run, everything else is refused, the file is untouched.
    func testReadOnlyKeepsSettingsInMemoryOnly() async throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["schemaVersion"] = SaveFile.currentVersion + 1
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: file.url)
        let store = Store(file: file)
        XCTAssertNotNil(store.readOnlyReason)

        let changed = await store.changeSettings { $0.weeklyGoal = 5 }
        XCTAssertTrue(changed)
        XCTAssertEqual(store.settings.weeklyGoal, 5)
        let finished = store.finished, templates = store.templates
        let added = await store.addSamples(), cleared = await store.clearSamples()
        let saved = await store.saveTemplate(Template(name: "New"), isNew: true), deleted = await store.deleteTemplate(templates[0].id)
        XCTAssertEqual([added, cleared, saved, deleted], [false, false, false, false])
        XCTAssertEqual(store.finished, finished)
        XCTAssertEqual(store.templates, templates)
        store.flushSave()
        XCTAssertEqual(try Data(contentsOf: file.url), data)
        XCTAssertEqual(Store(file: file).settings.weeklyGoal, 3, "gone with the next start")
    }

    func testUnitChangesOnlyWhatIsShown() async throws {
        for unit in [WeightUnit.lb, .kg, .lb] {
            let ok = await store.change { $0.settings.unit = unit }
            XCTAssertTrue(ok)
            XCTAssertEqual(store.finished, [mine])
            XCTAssertEqual(store.active, live)
            XCTAssertEqual(try onDisk().finished[0].exercises[0].sets[0].weightKg, 61.234567)
        }
    }

    func testClearingSamplesLeavesEverythingElse() async throws {
        let added = await store.addSamples()
        XCTAssertTrue(added)
        let n = store.finished.count, templates = store.templates
        XCTAssertGreaterThan(n, 10)
        XCTAssertEqual(store.settings.unit, .kg, "samples don't change a setting")
        let again = await store.addSamples()
        XCTAssertTrue(again)
        XCTAssertEqual(store.finished.count, n, "never twice")
        XCTAssertEqual(store.templates, templates)

        store.failCommits = 1
        let failed = await store.clearSamples()
        XCTAssertFalse(failed)
        XCTAssertEqual(store.finished.count, n)

        let cleared = await store.clearSamples()
        XCTAssertTrue(cleared)
        XCTAssertFalse(store.hasSampleData)
        XCTAssertEqual(store.finished, [mine])
        XCTAssertEqual(store.active, live)
        XCTAssertEqual(store.templates, templates)
        XCTAssertEqual(store.trainedExercises.map(\.name), ["Bench press"], "Progress follows")
        XCTAssertEqual(try onDisk().finished.map(\.id), [mine.id])
    }

    func testExportIsTheNewestDataInItsOwnFile() async throws {
        store.settings.name = "Demo"
        let urls = try await store.makeExport()
        XCTAssertEqual(urls.count, 1)
        let url = urls[0]
        XCTAssertTrue(url.lastPathComponent.hasPrefix("Again workouts "))
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let snap = try dec.decode(Store.Snapshot.self, from: Data(contentsOf: url))
        XCTAssertEqual(snap.finished.map(\.id), [mine.id])
        XCTAssertEqual(snap.settings.name, "Demo")
        ExportFile.remove(url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))

        let before = try Data(contentsOf: file.url)
        let copy = try ExportFile.copy(file.url)
        XCTAssertEqual(try Data(contentsOf: copy), before)
        ExportFile.remove(copy)
        XCTAssertEqual(try Data(contentsOf: file.url), before, "the original stays")
        XCTAssertThrowsError(try ExportFile.write(store.snapshot, in: dir.appendingPathComponent("missing")))
    }

    /// What only the newer app knows must be in the export, so the file itself is handed over. What
    /// changed in this run is saved nowhere: it goes along as a second, normal export.
    func testExportOfANewerFileIsThatFileAndWhatChanged() async throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["schemaVersion"] = SaveFile.currentVersion + 1
        json["somethingNew"] = ["kept": true]
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: file.url)
        let store = Store(file: file)

        let same = try await store.makeExport()
        XCTAssertEqual(same.count, 1, "nothing changed, nothing to add")
        XCTAssertTrue(same[0].lastPathComponent.hasPrefix("Again original data "))
        XCTAssertEqual(try Data(contentsOf: same[0]), data)

        store.active?.exercises[0].sets[0].done = true
        let both = try await store.makeExport()
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(try Data(contentsOf: both[0]), data)
        XCTAssertTrue(both[1].lastPathComponent.hasPrefix("Again workouts "))
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let now = try dec.decode(Store.Snapshot.self, from: Data(contentsOf: both[1]))
        XCTAssertEqual(now.active?.id, live.id)
        XCTAssertEqual(now.active?.exercises[0].sets[0].done, true)
        XCTAssertEqual(now.finished.map(\.id), [mine.id])

        (same + both).forEach(ExportFile.remove)
        for url in same + both { XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path)) }
        XCTAssertEqual(try Data(contentsOf: file.url), data, "the original stays")

        // Gone meanwhile: a failure to report, not an export without the unknown parts.
        try FileManager.default.removeItem(at: file.url)
        do { _ = try await store.makeExport(); XCTFail("expected an error") } catch {}
    }

    /// A changed setting alone is enough for the second file; so is a newer file this app can't read at all.
    func testSecondFileForAChangedSettingOnly() async throws {
        let was = store.snapshot
        let data = try JSONEncoder().encode(was)
        var now = was
        now.settings.weeklyGoal = 5
        let one = try ExportFile.write(original: data, and: was, in: dir), two = try ExportFile.write(original: data, and: now, in: dir)
        XCTAssertEqual([one.count, two.count], [1, 2])
        let unknown = Data(#"{"schemaVersion":99,"finished":"elsewhere"}"#.utf8)
        let empty = Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: [])
        let left = try ExportFile.write(original: unknown, and: empty, in: dir), right = try ExportFile.write(original: unknown, and: now, in: dir)
        XCTAssertEqual([left.count, right.count], [1, 2])
        XCTAssertEqual(try Data(contentsOf: left[0]), unknown)
    }

    func testOnlyTheSystemsCompletedCountsAsShared() {
        XCTAssertEqual(ShareOutcome(completed: true, error: nil), .completed)
        XCTAssertEqual(ShareOutcome(completed: false, error: nil), .cancelled)
        XCTAssertEqual(ShareOutcome(completed: true, error: CocoaError(.fileNoSuchFile)), .failed)
        XCTAssertEqual(ShareOutcome(completed: false, error: CocoaError(.fileNoSuchFile)), .failed)
    }

    func testProgressListsOnlyLoggedExercises() {
        var w = Workout(name: "Pull", start: .now.addingTimeInterval(-3600))
        w.exercises = [ExerciseEntry(name: "Pull-up", sets: [SetEntry(reps: 8)]),
                       ExerciseEntry(name: "Flat bench press", sets: [SetEntry(weightKg: 60, reps: 5, done: true)])]
        store.finished.append(w)
        XCTAssertEqual(store.latestExercise, "Flat bench press", "the first with a logged set")
        XCTAssertEqual(store.trainedExercises.map(\.sessions), [2], "an alias is the same exercise")
        XCTAssertEqual(store.sessions("Bench press").map(\.workoutID), [mine.id, w.id])
    }
}
