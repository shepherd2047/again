import XCTest
@testable import Again

/// Renaming, removing and bringing back the owner's own exercises (#58). Its own folder, made-up data.
@MainActor
final class YourExercisesTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("exercises-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        suite = "exercises-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        store = nil
        UserDefaults().removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: dir)
    }

    private let press = "Pause Press", hold = "Wall Sit Hold"

    /// Two and a half years, with the own exercises in history (every third and fourth workout, written
    /// in other capitals and with spaces), in the live workout and in a template.
    private func load(custom: [ExerciseInfo]? = nil, spell: [String]? = nil) throws {
        var history = SyntheticHistory.make()
        let spellings = spell ?? [press, "pause press", "  PAUSE PRESS "]
        for i in history.indices where i % 3 == 0 {
            history[i].exercises.append(ExerciseEntry(name: spellings[i % spellings.count], note: "n\(i)", sets: [
                SetEntry(weightKg: 40 + Double(i % 50) * 0.5, reps: 5, done: true)]))
        }
        for i in history.indices where i % 4 == 0 {
            history[i].exercises.append(ExerciseEntry(name: hold, sets: [SetEntry(seconds: 30 + i % 90, done: true)]))
        }
        history[1].sample = true
        let live = Workout(name: "Live", start: .now, exercises: [ExerciseEntry(name: spellings[0], sets: [SetEntry()])])
        let template = Template(name: "T", items: [TemplateItem(exerciseName: spellings[0]), TemplateItem(exerciseName: "Squat")])
        try file.write(Store.Snapshot(finished: history, active: live, settings: Settings(), templates: [template],
                                      customExercises: custom ?? [ExerciseInfo(name: press, bodyPart: .chest, equipment: .barbell),
                                                                  ExerciseInfo(name: hold, logType: .duration)]))
        store = Store(file: file)
    }

    private func onDisk() throws -> Store.Snapshot {
        guard case .loaded(let s) = file.load() else { throw CocoaError(.fileReadUnknown) }
        return s
    }

    private func bytes() throws -> Data { try Data(contentsOf: file.url) }

    /// Everything about an exercise that history shows, by its current name.
    private struct Facts: Equatable {
        var sessions: [RecordIndex.SessionFacts]
        var e1RM: RecordIndex.Best?
        var best: RecordIndex.Best?
        var repBest: [Int: RecordIndex.Best]
        var last: [SetEntry]
        var events: [UUID]
        var volume: [Double]
        var workouts: Int
        var sets: Int
    }

    private func facts(_ name: String) throws -> Facts {
        let r = try XCTUnwrap(store.records.records(store.exerciseKey(name)))
        let probe = Workout(name: "Next", start: .now)
        return Facts(sessions: r.sessions, e1RM: r.e1RM, best: r.best, repBest: r.repBest,
                     last: store.earlierSets(name, before: probe),
                     events: store.finished.flatMap { store.records.events($0.id).map(\.set.id) },
                     volume: store.finished.map { store.volumeKg($0) },
                     workouts: store.finished.count, sets: store.finished.reduce(0) { $0 + $1.doneSetCount })
    }

    /// The workout with every name taken out, to show that nothing else changed.
    private func nameless(_ all: [Workout]) -> [Workout] {
        all.map { w in
            var w = w
            for i in w.exercises.indices { w.exercises[i].name = "" }
            return w
        }
    }

    // MARK: Rename

    func testRenameReachesAllFourPlacesInOneWriteAndNothingElseChanges() async throws {
        try load()
        let before = store.snapshot
        let was = try facts(press), timed = try facts(hold)
        let ok = await store.renameExercise(press, to: "  Paused Bench ", defaults: defaults)
        XCTAssertTrue(ok)
        let disk = try onDisk()
        for s in [disk, store.snapshot] {
            XCTAssertEqual(s.customExercises.map(\.name), ["Paused Bench", hold])
            XCTAssertEqual(s.templates[0].items.map(\.exerciseName), ["Paused Bench", "Squat"])
            XCTAssertEqual(s.active?.exercises.map(\.name), ["Paused Bench"])
            XCTAssertFalse(s.finished.contains { $0.exercises.contains { $0.name.lowercased().contains("pause press") } })
            XCTAssertEqual(nameless(s.finished), nameless(before.finished))
            XCTAssertEqual(s.templates[0].id, before.templates[0].id)
            XCTAssertEqual(s.templates[0].items.map(\.id), before.templates[0].items.map(\.id))
            XCTAssertEqual(s.settings, before.settings)
        }
        XCTAssertEqual(disk.finished, store.finished)
        let now = try facts("Paused Bench")
        XCTAssertEqual(now, was)
        XCTAssertEqual(try facts(hold), timed)
        XCTAssertNil(store.records.records(store.exerciseKey(press)))
    }

    func testAFailedRenameChangesNothing() async throws {
        try load()
        let data = try bytes(), before = store.snapshot
        defaults.set(15.0, forKey: BarChoice.key("pause press", .kg))
        store.failCommits = 1
        let ok = await store.renameExercise(press, to: "Paused Bench", defaults: defaults)
        XCTAssertFalse(ok)
        XCTAssertEqual(try bytes(), data)
        XCTAssertEqual(store.finished, before.finished)
        XCTAssertEqual(store.customExercises, before.customExercises)
        XCTAssertEqual(store.templates, before.templates)
        XCTAssertEqual(store.active, before.active)
        XCTAssertEqual(defaults.double(forKey: BarChoice.key("pause press", .kg)), 15)
    }

    func testChangesMadeDuringASlowRenameSurvive() async throws {
        try load()
        store.ending = .replace(name: "Other", items: [TemplateItem(exerciseName: "pause press", sets: 2)])
        store.commitDelay = 0.3
        let renaming = Task { await store.renameExercise(press, to: "Paused Bench", defaults: defaults) }
        try await Task.sleep(for: .milliseconds(100))
        let ex = try XCTUnwrap(store.active?.exercises.first)
        store.updateSet(ex.id, ex.sets[0].id) { $0.reps = 7 }
        store.addExercise(name: "pause press")
        store.settings.weeklyGoal = 6
        let ok = await renaming.value
        XCTAssertTrue(ok)
        store.flushSave()
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.active?.exercises.map(\.name), ["Paused Bench", "Paused Bench"])
            XCTAssertEqual(s.active?.exercises.first?.sets.first?.reps, 7)
            XCTAssertEqual(s.settings.weeklyGoal, 6)
        }
        guard case .replace(_, let items)? = store.ending else { return XCTFail("still asking") }
        XCTAssertEqual(items.map(\.exerciseName), ["Paused Bench"])
        XCTAssertEqual(store.renamed?.from, "pause press")
        XCTAssertEqual(store.renamed?.to, "Paused Bench")
    }

    func testRenamingAnExerciseThatShadowsABuiltInAlias() async throws {
        let builtIn = try XCTUnwrap(Library.builtIn.first { !($0.aliases ?? []).isEmpty })
        let alias = try XCTUnwrap(builtIn.aliases?.first)
        var history = [Workout(name: "A", start: .now.addingTimeInterval(-86_400), exercises: [
            ExerciseEntry(name: alias, sets: [SetEntry(weightKg: 50, reps: 5, done: true)]),
            ExerciseEntry(name: builtIn.name, sets: [SetEntry(weightKg: 90, reps: 5, done: true)])])]
        history[0].end = history[0].start.addingTimeInterval(600)
        try file.write(Store.Snapshot(finished: history, active: nil, settings: Settings(), templates: [],
                                      customExercises: [ExerciseInfo(name: alias)]))
        store = Store(file: file)
        // Its own name in other capitals is still its own.
        XCTAssertNil(store.renameProblem(alias, to: alias.uppercased(), used: store.namesInUse(besides: alias)))
        let ok = await store.renameExercise(alias, to: "My own lift", defaults: defaults)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.finished[0].exercises.map(\.name), ["My own lift", builtIn.name])
    }

    func testCapitalsAndSpacingOfItsOwnName() async throws {
        try load()
        defaults.set(15.0, forKey: BarChoice.key("pause press", .kg))
        var ok = await store.renameExercise(press, to: "PAUSE press", defaults: defaults)
        XCTAssertTrue(ok)
        XCTAssertEqual(Set(store.finished.flatMap(\.exercises).map(\.name).filter { $0.lowercased() == "pause press" }), ["PAUSE press"])
        XCTAssertEqual(defaults.double(forKey: BarChoice.key("pause press", .kg)), 15)
        ok = await store.renameExercise("PAUSE press", to: "PausePress", defaults: defaults)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.templates[0].items[0].exerciseName, "PausePress")
        XCTAssertEqual(defaults.double(forKey: BarChoice.key("pausepress", .kg)), 15)
        XCTAssertNil(defaults.object(forKey: BarChoice.key("pause press", .kg)))
    }

    func testTheChosenBarMovesForBothUnits() async throws {
        try load()
        defaults.set(15.0, forKey: BarChoice.key("pause press", .kg))
        defaults.set(35.0, forKey: BarChoice.key("pause press", .lb))
        let ok = await store.renameExercise(press, to: "Paused Bench", defaults: defaults)
        XCTAssertTrue(ok)
        XCTAssertEqual(defaults.double(forKey: BarChoice.key("paused bench", .kg)), 15)
        XCTAssertEqual(defaults.double(forKey: BarChoice.key("paused bench", .lb)), 35)
        XCTAssertNil(defaults.object(forKey: BarChoice.key("pause press", .kg)))
        XCTAssertNil(defaults.object(forKey: BarChoice.key("pause press", .lb)))
    }

    func testNamesThatAreRefused() async throws {
        try load()
        // Known only from past workouts, the live one, a template.
        store.finished[0].exercises.append(ExerciseEntry(name: "Old Favourite", sets: [SetEntry(reps: 1, done: true)]))
        store.addExercise(name: "Only Live")
        store.templates[0].items.append(TemplateItem(exerciseName: "Only Template"))
        let used = store.namesInUse(besides: press)
        for name in ["", "   ", hold, "wall sit hold", "Squat", "bench press", "Old Favourite", "oldfavourite", "only live", "Only Template"] {
            XCTAssertNotNil(store.renameProblem(press, to: name, used: used), name)
            let ok = await store.renameExercise(press, to: name, defaults: defaults)
            XCTAssertFalse(ok, name)
        }
        let builtIn = try XCTUnwrap(Library.builtIn.first { !($0.aliases ?? []).isEmpty })
        XCTAssertNotNil(store.renameProblem(press, to: try XCTUnwrap(builtIn.aliases?.first), used: used))
        XCTAssertEqual(store.customExercises[0].name, press)
        // A built-in one is never renamed or removed.
        let squat = await store.renameExercise("Squat", to: "My squat", defaults: defaults)
        XCTAssertFalse(squat)
        let gone = await store.removeExercise(named: "Squat")
        XCTAssertFalse(gone)
    }

    func testTheNameIsCheckedAgainWhenItsTurnComes() async throws {
        try load()
        store.commitDelay = 0.2
        let first = Task { await store.createExercise(ExerciseInfo(name: "Paused Bench")) }
        try await Task.sleep(for: .milliseconds(50))
        let ok = await store.renameExercise(press, to: "Paused Bench", defaults: defaults)
        let made = await first.value
        XCTAssertTrue(made)
        XCTAssertFalse(ok)
        XCTAssertEqual(store.customExercises[0].name, press)
    }

    func testRawKeepsEverythingButTheNameAndTheFlag() async throws {
        let json = #"{"name":"Pause Press","logType":"duration","bodyPart":7,"other":{"a":[1,2]}}"#
        let odd = try JSONDecoder().decode(ExerciseInfo.self, from: Data(json.utf8))
        XCTAssertNotNil(odd.raw)
        try load(custom: [odd])
        var ok = await store.renameExercise(press, to: "Paused Bench", defaults: defaults)
        XCTAssertTrue(ok)
        func written() throws -> [String: Any] {
            let o = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes()) as? [String: Any])
            return try XCTUnwrap((o["customExercises"] as? [[String: Any]])?.first)
        }
        var want: [String: Any] = ["name": "Paused Bench", "logType": "duration", "bodyPart": 7, "other": ["a": [1, 2]]]
        XCTAssertEqual(try written() as NSDictionary, want as NSDictionary)
        ok = await store.removeExercise(named: "Paused Bench")
        XCTAssertTrue(ok)
        want["hidden"] = true
        XCTAssertEqual(try written() as NSDictionary, want as NSDictionary)
        XCTAssertTrue(try onDisk().customExercises[0].isHidden)
        ok = await store.bringBackExercise(named: "Paused Bench")
        XCTAssertTrue(ok)
        want["hidden"] = nil
        XCTAssertEqual(try written() as NSDictionary, want as NSDictionary)
    }

    func testDamagedEntriesKeepTheOldName() async throws {
        let damaged = #"{"name":"no start","exercises":[{"name":"Pause Press"}]}"#
        let data = Data("""
        {"schemaVersion":2,"finished":[\(damaged)],"settings":{},"templates":[],"customExercises":[{"name":"Pause Press"}]}
        """.utf8)
        try data.write(to: file.url)
        store = Store(file: file)
        var ok = await store.renameExercise(press, to: "Paused Bench", defaults: defaults)
        XCTAssertTrue(ok)
        XCTAssertEqual(Store.damagedNames(try onDisk().damaged), ["Pause Press"])
        XCTAssertEqual(try onDisk().customExercises.map(\.name), ["Paused Bench"])
        // The old name still stands for something else.
        ok = await store.renameExercise("Paused Bench", to: press, defaults: defaults)
        XCTAssertFalse(ok)
    }

    func testAnExerciseUsedOnlyInADamagedEntryIsHidden() async throws {
        let data = Data("""
        {"schemaVersion":2,"finished":[{"exercises":[{"name":"pause press"}]}],"settings":{},"templates":[],"customExercises":[{"name":"Pause Press"}]}
        """.utf8)
        try data.write(to: file.url)
        store = Store(file: file)
        let ok = await store.removeExercise(named: press)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.customExercises.map(\.hidden), [true])
    }

    // MARK: Remove

    func testRemovingAUsedOneHidesItAndChangesNothingElse() async throws {
        try load()
        let before = store.snapshot
        let press0 = try facts(press), hold0 = try facts(hold)
        for name in [press, hold] {
            let ok = await store.removeExercise(named: name)
            XCTAssertTrue(ok)
        }
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.customExercises.map(\.hidden), [true, true])
            XCTAssertEqual(s.finished, before.finished)
            XCTAssertEqual(s.templates, before.templates)
            XCTAssertEqual(s.active, before.active)
        }
        XCTAssertEqual(try facts(press), press0)
        XCTAssertEqual(try facts(hold), hold0)
        XCTAssertEqual(store.logType(hold), .duration)
        XCTAssertFalse(store.trainedExercises.filter { $0.name == hold }.isEmpty, "Progress keeps it")

        // Offered nowhere, also not as a name from history.
        let lower = [press.lowercased(), hold.lowercased()]
        func offered(_ names: [String]) -> Bool { names.contains { lower.contains(Store.ownNames(one: $0)) } }
        XCTAssertFalse(offered(store.allExercises.map(\.name)))
        XCTAssertFalse(offered(store.searchExercises("pause", bodyPart: nil, equipment: nil).map(\.name)))
        XCTAssertFalse(offered(store.searchExercises("wall sit", bodyPart: nil, equipment: nil).map(\.name)))
        XCTAssertFalse(offered(store.recentExercises(limit: 100)))
        XCTAssertFalse(offered(store.recentSessions(limit: 100).flatMap(\.exercises)))

        let made = await store.createExercise(ExerciseInfo(name: "pause press"))
        XCTAssertFalse(made)
        let other = await store.createExercise(ExerciseInfo(name: "Other"))
        XCTAssertTrue(other)
        XCTAssertEqual(store.renameProblem("Other", to: press, used: store.namesInUse(besides: "Other")),
                       "You removed Pause Press. Bring it back in Settings, Your exercises.")

        let back = await store.bringBackExercise(named: press)
        XCTAssertTrue(back)
        XCTAssertNil(store.ownExercise(press)?.hidden)
        XCTAssertNil(try onDisk().customExercises[0].hidden)
        XCTAssertTrue(offered(store.allExercises.map(\.name)))
    }

    func testRemovingAnUnusedOneDeletesIt() async throws {
        try load()
        let made = await store.createExercise(ExerciseInfo(name: "Unused"))
        XCTAssertTrue(made)
        let before = store.snapshot
        store.failCommits = 1
        var ok = await store.removeExercise(named: "Unused")
        XCTAssertFalse(ok)
        XCTAssertEqual(store.customExercises, before.customExercises)
        ok = await store.removeExercise(named: "Unused")
        XCTAssertTrue(ok)
        XCTAssertEqual(store.customExercises.map(\.name), [press, hold])
        XCTAssertEqual(try onDisk().customExercises.map(\.name), [press, hold])
        XCTAssertEqual(store.finished, before.finished)
    }

    func testOneUsedDuringTheWriteIsHiddenNotDeleted() async throws {
        try load()
        _ = await store.createExercise(ExerciseInfo(name: "Unused", logType: .duration))
        store.commitDelay = 0.3
        let removing = Task { await store.removeExercise(named: "Unused") }
        try await Task.sleep(for: .milliseconds(100))
        store.addExercise(name: "Unused")
        let ok = await removing.value
        XCTAssertTrue(ok)
        store.flushSave()
        for s in [try onDisk(), store.snapshot] {
            XCTAssertEqual(s.customExercises.last?.name, "Unused")
            XCTAssertEqual(s.customExercises.last?.hidden, true)
        }
    }

    func testCountsAreWorkoutsPerExercise() throws {
        try load()
        let counts = Store.uses(store.finished, store.customExercises)
        let want = store.finished.filter { $0.exercises.contains { Store.ownNames(one: $0.name) == "pause press" } }.count
        XCTAssertEqual(counts["pause press"], want)
    }

    // MARK: Version 3

    /// A version 2 file, with an exercise the app can't fully read, loads and is written as version 3.
    func testVersionTwoFileRoundTrip() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "v2-2026-12", withExtension: "json"))
        try Data(contentsOf: url).write(to: file.url)
        store = Store(file: file)
        XCTAssertEqual(try onDisk().schemaVersion, 2)
        XCTAssertNil(store.readOnlyReason)
        XCTAssertEqual(store.customExercises.map(\.hidden), [nil, nil])
        let before = store.finished
        let ok = await store.removeExercise(named: "Wall Sit Hold")
        XCTAssertTrue(ok)
        let disk = try onDisk()
        XCTAssertEqual(disk.schemaVersion, 3)
        XCTAssertEqual(disk.finished, before)
        XCTAssertEqual(disk.finished[0].exercises[0].sets[0].weightKg, 61.2349)
        XCTAssertEqual(disk.customExercises.map(\.hidden), [nil, true])
        XCTAssertNotNil(disk.customExercises[1].raw)
    }

    func testHiddenRoundTripsOnLongHistory() throws {
        var hidden = ExerciseInfo(name: press)
        hidden.setHidden(true)
        let history = SyntheticHistory.make()
        try file.write(Store.Snapshot(finished: history, active: nil, settings: Settings(), templates: [], customExercises: [hidden]))
        let s = try onDisk()
        XCTAssertEqual(s.schemaVersion, 3)
        XCTAssertEqual(s.finished, history)
        XCTAssertEqual(s.customExercises, [hidden])
    }

    /// The same letters written as one code point or two are one name.
    func testAccentedNamesMatchInEitherUnicodeForm() async throws {
        let composed = "D\u{00E9}velopp\u{00E9}", split = "De\u{0301}veloppe\u{0301}"
        var w = Workout(name: "W", start: .now)
        w.exercises = [ExerciseEntry(name: composed, sets: []), ExerciseEntry(name: " " + split.uppercased(), sets: [])]
        try file.write(Store.Snapshot(finished: [w], active: nil, settings: Settings(), templates: [],
                                      customExercises: [ExerciseInfo(name: split), ExerciseInfo(name: "Other")]))
        store = Store(file: file)
        Store.writer.sync {}
        XCTAssertNotNil(store.renameProblem("Other", to: composed, used: store.namesInUse(besides: "Other")))
        let done = await store.renameExercise(composed, to: "Bench Throw", defaults: UserDefaults(suiteName: dir.lastPathComponent)!)
        XCTAssertTrue(done)
        XCTAssertEqual(try onDisk().finished[0].exercises.map(\.name), ["Bench Throw", "Bench Throw"])
    }

    func testUndoAfterARenameUsesTheNewName() async throws {
        try load()
        let entry = ExerciseEntry(name: press, sets: [SetEntry()])
        var item = UndoItem(message: "\(press) removed", exercise: entry, index: 0)
        let done = await store.renameExercise(press, to: "Slow Press", defaults: UserDefaults(suiteName: dir.lastPathComponent)!)
        XCTAssertTrue(done)
        item.follow(try XCTUnwrap(store.renamed))
        XCTAssertEqual(item.exercise.name, "Slow Press")
        XCTAssertEqual(item.message, "Slow Press removed")
        XCTAssertEqual(item.exercise.id, entry.id)
    }
}
