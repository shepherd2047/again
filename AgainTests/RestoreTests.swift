import XCTest
@testable import Again

/// Restoring from a backup and undoing that (#48). Its own folder, made-up data.
@MainActor
final class RestoreTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private var history: [Workout] = []

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("restore-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        history = SyntheticHistory.make()
    }

    override func tearDown() async throws {
        store = nil
        try? FileManager.default.removeItem(at: dir)
    }

    private func current(active: Workout? = nil, extra: String = "") throws {
        var s = Store.Snapshot(finished: history, active: active, settings: Settings(),
                               templates: [Template(name: "Now", items: [TemplateItem(exerciseName: "Squat")])],
                               customExercises: [ExerciseInfo(name: "Now Exercise")])
        s.settings.name = "Now"
        try file.write(s)
        store = Store(file: file)
        Store.writer.sync {}
        // The daily copy made at launch is not part of these tests.
        try? FileManager.default.removeItem(at: file.backupsDirectory)
    }

    private func older(_ drop: Int = 10) -> Store.Snapshot {
        var s = Store.Snapshot(finished: Array(history.dropLast(drop)), active: nil, settings: Settings(),
                               templates: [Template(name: "Then")], customExercises: [ExerciseInfo(name: "Then Exercise")])
        s.settings.name = "Then"
        return s
    }

    @discardableResult
    private func put(_ data: Data, _ name: String) throws -> URL {
        try FileManager.default.createDirectory(at: file.backupsDirectory, withIntermediateDirectories: true)
        let url = file.backupsDirectory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func onDisk() throws -> Store.Snapshot {
        guard case .loaded(let s) = file.load() else { throw CocoaError(.fileReadUnknown) }
        return s
    }

    private func summary(_ b: SaveFile.Backup) -> SaveFile.Summary? {
        if case .usable(let s) = b.content { s } else { nil }
    }

    func testListsDailyLegacyAndSafetyCopiesNewestFirst() throws {
        let data = try JSONEncoder().encode(older())
        try put(data, "again-2025-03-02.json")
        try put(data, "\(LegacyNames.backupPrefix)2025-03-01.json")
        try put(Data("nonsense".utf8), "again-2025-02-28.json")
        try put(Data(#"{"schemaVersion":99,"finished":[]}"#.utf8), "again-2025-02-27.json")
        try current()
        try put(data, "again-2025-03-02.json")
        try put(data, "\(LegacyNames.backupPrefix)2025-03-01.json")
        try put(Data("nonsense".utf8), "again-2025-02-28.json")
        try put(Data(#"{"schemaVersion":99,"finished":[]}"#.utf8), "again-2025-02-27.json")
        let copy = try file.writeSafetyCopy(store.snapshot)
        let list = file.restoreList()
        XCTAssertEqual(list.map(\.kind), [.beforeRestore, .daily, .daily, .daily, .daily])
        XCTAssertEqual(list[0].url.lastPathComponent, copy.lastPathComponent)
        XCTAssertEqual(summary(list[1])?.workouts, history.count - 10)
        XCTAssertEqual(summary(list[1])?.latest, history.dropLast(10).map(\.start).max())
        XCTAssertNotNil(summary(list[2]), "the old name")
        XCTAssertEqual(list[3].content, .unreadable)
        XCTAssertEqual(list[4].content, .newer)
        XCTAssertEqual(try file.backups().count, 4, "safety copies are no daily backups")
    }

    func testRestoreReplacesDataButNotSettingsAndUndoGivesItBack() async throws {
        try current()
        let was = store.snapshot
        let backup = older()
        let source = try put(try JSONEncoder().encode(backup), "again-2025-03-02.json")
        let sourceBytes = try Data(contentsOf: source)
        _ = store.records
        let result = await store.restore(try SaveFile.read(source))
        XCTAssertEqual(result, .restored)
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.finished, backup.finished)
            XCTAssertEqual(s.templates, backup.templates)
            XCTAssertEqual(s.customExercises, backup.customExercises)
            XCTAssertEqual(s.settings.name, "Now")
            XCTAssertNil(s.active)
        }
        XCTAssertEqual(try Data(contentsOf: source), sourceBytes)
        XCTAssertEqual(store.stats.counted.count, backup.finished.count)
        XCTAssertEqual(store.records.newestFirst.count, backup.finished.count)
        let days = HistoryDays()
        days.update(store)
        XCTAssertEqual(days.days.reduce(0) { $0 + $1.workouts.count }, backup.finished.count)

        let copy = try XCTUnwrap(file.safetyCopies().first)
        let undone = await store.restore(try SaveFile.read(copy))
        XCTAssertEqual(undone, .restored)
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.finished, was.finished)
            XCTAssertEqual(s.templates, was.templates)
            XCTAssertEqual(s.customExercises, was.customExercises)
            XCTAssertEqual(s.settings, was.settings)
        }
    }

    func testRestoresOlderVersionsAndTheOldName() async throws {
        for name in ["v0-main-2026-12", "v0-pr1-imported", "v0-sparse-keys", "v1-2026-12", "v2-2026-12"] {
            try current()
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
            let copy = try put(try Data(contentsOf: url), "\(LegacyNames.backupPrefix)2025-01-01.json")
            let backup = try SaveFile.read(copy)
            let result = await store.restore(backup)
            XCTAssertEqual(result, .restored, name)
            let s = try onDisk()
            XCTAssertEqual(s.schemaVersion, SaveFile.currentVersion, name)
            XCTAssertEqual(s.finished.count, backup.finished.count, name)
            XCTAssertEqual(s.templates.count, backup.templates.count, name)
            XCTAssertEqual(s.customExercises, backup.customExercises, name)
            XCTAssertEqual(s.settings.name, "Now", name)
            XCTAssertNil(s.active, name)
        }
    }

    func testDamagedEntriesGoIntoTheSafetyCopyAndComeFromTheBackup() async throws {
        let bad = { (n: Int) in #"{"name":"no start \#(n)"}"# }
        try Data("""
        {"schemaVersion":3,"finished":[\(bad(1))],"active":{"name":"no start live"},"settings":{},"templates":[5],"customExercises":[6]}
        """.utf8).write(to: file.url)
        store = Store(file: file)
        Store.writer.sync {}
        let was = store.damaged
        let backup = try put(Data("""
        {"schemaVersion":3,"finished":[\(bad(2)),\(bad(3))],"settings":{},"templates":[7],"customExercises":[8]}
        """.utf8), "again-2025-03-02.json")
        let result = await store.restore(try SaveFile.read(backup))
        XCTAssertEqual(result, .restored)
        let now = try onDisk().damaged
        XCTAssertEqual(now.workouts.count, 2)
        XCTAssertEqual(now.templates, [.int(7)])
        XCTAssertEqual(now.exercises, [.int(8)])
        XCTAssertNil(now.live)
        XCTAssertEqual(now, store.damaged)
        let kept = try SaveFile.read(try XCTUnwrap(file.safetyCopies().first)).damaged
        XCTAssertEqual(kept, was)
    }

    func testAnUnreadableLiveWorkoutSurvivesRestoreAndUndo() async throws {
        let live = #"{"name":"no start live"}"#
        try Data(#"{"schemaVersion":3,"finished":[],"active":\#(live),"settings":{}}"#.utf8).write(to: file.url)
        store = Store(file: file)
        Store.writer.sync {}
        let entry = try XCTUnwrap(store.damaged.live)

        let first = await store.restore(older())
        XCTAssertEqual(first, .restored)
        let copy = try XCTUnwrap(file.safetyCopies().first)
        XCTAssertEqual(try SaveFile.read(copy).damaged.live, entry)

        let undone = await store.restore(try SaveFile.read(copy))
        XCTAssertEqual(undone, .restored)
        XCTAssertEqual(store.damaged.workouts, [entry])
        XCTAssertEqual(try onDisk().damaged.workouts, [entry])
        // Another launch and save keep it.
        store = Store(file: file)
        store.settings.weeklyGoal = 5
        store.flushSave()
        XCTAssertEqual(try onDisk().damaged.workouts, [entry])
    }

    func testDamagedSettingsStayThroughARestore() async throws {
        try Data(#"{"schemaVersion":3,"finished":[],"settings":{"weeklyGoal":"lots"}}"#.utf8).write(to: file.url)
        store = Store(file: file)
        Store.writer.sync {}
        XCTAssertFalse(store.settings.isWhole)
        let result = await store.restore(older())
        XCTAssertEqual(result, .restored)
        XCTAssertFalse(try onDisk().settings.isWhole)
        XCTAssertTrue(String(decoding: try Data(contentsOf: file.url), as: UTF8.self).contains(#""lots""#))
    }

    func testSampleWorkoutsInABackupComeBackAsTheyAre() async throws {
        try current()
        var backup = older()
        backup.finished[0].sample = true
        let source = try put(try JSONEncoder().encode(backup), "again-2025-03-02.json")
        let result = await store.restore(try SaveFile.read(source))
        XCTAssertEqual(result, .restored)
        XCTAssertEqual(try onDisk().finished, backup.finished)
        XCTAssertEqual(store.finished, backup.finished)
    }

    func testRestorePrunesToThreeSafetyCopies() async throws {
        try current()
        for i in 0..<4 { _ = try file.writeSafetyCopy(older(), now: .now.addingTimeInterval(-100 + Double(i))) }
        let newestOld = file.safetyCopies().prefix(2).map(\.lastPathComponent)
        let result = await store.restore(older(20))
        XCTAssertEqual(result, .restored)
        let after = file.safetyCopies()
        XCTAssertEqual(after.count, SaveFile.safetyCopiesKept)
        XCTAssertEqual(after.dropFirst().map(\.lastPathComponent), newestOld)
        XCTAssertEqual(try SaveFile.read(after[0]).finished.count, history.count)
    }

    /// A copy that reads back as something else than what went in is removed, and the write stops.
    func testASafetyCopyThatReadsBackWrongIsRefused() throws {
        try current()
        var snap = store.snapshot
        // Written among the workouts and read back as one: not what went in.
        let workout = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(history[0]))
        snap.damaged.workouts = [workout]
        XCTAssertThrowsError(try file.writeSafetyCopy(snap)) {
            XCTAssertEqual($0 as? SaveFile.RestoreError, .safetyCopyWrong)
        }
        XCTAssertTrue(file.safetyCopies().isEmpty)
    }

    func testARenameQueuedBehindARestoreAppliesToTheRestoredData() async throws {
        try current()
        var backup = older()
        backup.customExercises = [ExerciseInfo(name: "Now Exercise")]
        backup.finished[0].exercises.append(ExerciseEntry(name: "Now Exercise", sets: []))
        store.commitDelay = 0.2
        let restoring = Task { await store.restore(backup) }
        try await Task.sleep(for: .milliseconds(50))
        let renaming = Task { await store.renameExercise("Now Exercise", to: "Later Name", defaults: UserDefaults(suiteName: dir.lastPathComponent)!) }
        let result = await restoring.value
        let renamed = await renaming.value
        XCTAssertEqual(result, .restored)
        XCTAssertTrue(renamed)
        let s = try onDisk()
        XCTAssertEqual(s.customExercises.map(\.name), ["Later Name"])
        XCTAssertEqual(s.finished.count, backup.finished.count)
        XCTAssertEqual(s.finished[0].exercises.last?.name, "Later Name")
    }

    func testAFailedSafetyCopyChangesNothing() async throws {
        try current()
        let data = try Data(contentsOf: file.url)
        // A file where the folder should be: the copy can't be written.
        try Data().write(to: file.backupsDirectory)
        let result = await store.restore(older())
        XCTAssertEqual(result, .failed)
        XCTAssertEqual(try Data(contentsOf: file.url), data)
        XCTAssertEqual(store.finished, history)
        XCTAssertEqual(store.templates.map(\.name), ["Now"])
    }

    func testAFailedWriteChangesNothingAndLeavesTheCopiesAlone() async throws {
        try current()
        for _ in 0..<3 { _ = try file.writeSafetyCopy(older(), now: .now.addingTimeInterval(-100)) }
        let copies = file.safetyCopies()
        let data = try Data(contentsOf: file.url)
        store.failCommits = 1
        let result = await store.restore(older())
        XCTAssertEqual(result, .failed)
        XCTAssertEqual(try Data(contentsOf: file.url), data)
        XCTAssertEqual(store.finished, history)
        XCTAssertEqual(file.safetyCopies().map(\.lastPathComponent), copies.map(\.lastPathComponent))
    }

    func testAChangeAfterThePreviewIsInTheSafetyCopy() async throws {
        try current()
        let backup = older()
        store.settings.weeklyGoal = 7
        var w = history[0]
        w.id = UUID()
        _ = await store.changeFinished { $0.append(w) }
        store.templates[0].name = "Changed, not saved yet"
        let result = await store.restore(backup)
        XCTAssertEqual(result, .restored)
        let kept = try SaveFile.read(try XCTUnwrap(file.safetyCopies().first))
        XCTAssertEqual(kept.finished.count, history.count + 1)
        XCTAssertEqual(kept.templates.map(\.name), ["Changed, not saved yet"])
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 7)
    }

    func testAWorkoutStartedDuringTheWriteStays() async throws {
        try current()
        store.commitDelay = 0.3
        let restoring = Task { await store.restore(older()) }
        try await Task.sleep(for: .milliseconds(100))
        store.begin(name: "Just started", items: [("Squat", 1)])
        store.settings.weeklyGoal = 6
        let result = await restoring.value
        XCTAssertEqual(result, .restored)
        store.flushSave()
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.active?.name, "Just started")
            XCTAssertEqual(s.settings.weeklyGoal, 6)
            XCTAssertEqual(s.finished.count, history.count - 10)
        }
    }

    func testRefusedWithAWorkoutOpen() async throws {
        try current(active: Workout(name: "Open", start: .now))
        let result = await store.restore(older())
        XCTAssertEqual(result, .refused("Finish or discard your current workout first."))
        XCTAssertEqual(store.finished.count, history.count)
        XCTAssertTrue(file.safetyCopies().isEmpty)
    }

    func testRefusedWhenAWorkoutOpensBeforeItsTurn() async throws {
        try current()
        store.commitDelay = 0.2
        let first = Task { await store.changeTemplates { $0.removeAll() } }
        try await Task.sleep(for: .milliseconds(50))
        let restoring = Task { await store.restore(older()) }
        try await Task.sleep(for: .milliseconds(50))
        store.begin(name: "Open", items: [("Squat", 1)])
        _ = await first.value
        let result = await restoring.value
        XCTAssertEqual(result, .refused("Finish or discard your current workout first."))
        XCTAssertEqual(store.finished.count, history.count)
        XCTAssertTrue(file.safetyCopies().isEmpty)
    }

    func testRefusedInAReadOnlyRun() async throws {
        let data = Data(#"{"schemaVersion":99,"finished":[]}"#.utf8)
        try data.write(to: file.url)
        store = Store(file: file)
        let result = await store.restore(older())
        XCTAssertEqual(result, .refused(try XCTUnwrap(store.readOnlyReason)))
        XCTAssertEqual(try Data(contentsOf: file.url), data)
        XCTAssertTrue(file.safetyCopies().isEmpty)
    }

    func testSafetyCopiesKeepThreeAndDailyPruningLeavesThem() throws {
        try current()
        let start = Date.now
        var made: [URL] = []
        for i in 0..<5 { made.append(try file.writeSafetyCopy(store.snapshot, now: start.addingTimeInterval(Double(i)))) }
        for i in 0..<10 {
            try file.backUpIfNeeded(now: start.addingTimeInterval(Double(i) * 86_400))
        }
        XCTAssertEqual(file.safetyCopies().count, 5, "the daily pruning never touches them")
        XCTAssertEqual(try file.backups().count, SaveFile.backupsKept)
        file.pruneSafetyCopies(keeping: made[4])
        XCTAssertEqual(file.safetyCopies().map(\.lastPathComponent), made[2...4].reversed().map(\.lastPathComponent))
        // The clock went back: the one just made is still kept.
        let early = try file.writeSafetyCopy(store.snapshot, now: start.addingTimeInterval(-999))
        file.pruneSafetyCopies(keeping: early)
        XCTAssertEqual(file.safetyCopies().map(\.lastPathComponent), [made[4], made[3], early].map(\.lastPathComponent))
        XCTAssertEqual(try file.backups().count, SaveFile.backupsKept)
    }

    func testTwoCopiesAtTheSameMomentDoNotOverwrite() throws {
        try current()
        let now = Date.now
        let a = try file.writeSafetyCopy(store.snapshot, now: now)
        let b = try file.writeSafetyCopy(older(), now: now)
        XCTAssertNotEqual(a.lastPathComponent, b.lastPathComponent)
        XCTAssertEqual(try SaveFile.read(a).finished.count, history.count)
    }
}
