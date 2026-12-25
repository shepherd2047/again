import XCTest
@testable import Tally

/// Finish and discard write first and let go after (design E02, E10, E04). Uses its own folder.
@MainActor
final class FinishTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private var live: Workout!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("finish-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        let done = { (kg: Double, reps: Int) in SetEntry(weightKg: kg, reps: reps, done: true) }
        live = Workout(name: "Upper Body", start: .now.addingTimeInterval(-1450))
        live.exercises = [
            ExerciseEntry(name: "Bench press", sets: [done(60, 5), done(60, 5), done(60, 6)]),
            ExerciseEntry(name: "Barbell row", sets: [done(40, 8), SetEntry(weightKg: 40, reps: 8)]),
            ExerciseEntry(name: "Squat", sets: [SetEntry()]),
        ]
        try file.write(Store.Snapshot(finished: [], active: live, settings: Settings(), templates: [], customExercises: []))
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

    func testFailedWriteKeepsEverythingAndRetrySavesOnce() async throws {
        store.rest.askedPermission = true
        store.rest.start(seconds: 90, anchor: live.exercises[1].sets[0].id)
        store.failCommits = 1
        let failed = await store.finish()
        XCTAssertNil(failed)
        XCTAssertEqual(store.active, live)
        XCTAssertTrue(store.finished.isEmpty)
        XCTAssertTrue(store.rest.isActive, "the rest runs on")
        XCTAssertEqual(try onDisk().active?.id, live.id)

        let ok = await store.finish()
        XCTAssertEqual(ok?.loggedSetCount, 4)
        XCTAssertEqual(ok?.exercises.map(\.name), ["Bench press", "Barbell row"])
        XCTAssertNil(store.active)
        XCTAssertFalse(store.rest.isActive)
        let again = await store.finish()
        XCTAssertNil(again)

        // As after a restart.
        store.flushSave()
        let snap = try onDisk()
        XCTAssertNil(snap.active)
        XCTAssertEqual(snap.finished.map(\.id), [live.id])
        XCTAssertEqual(snap.finished.first?.loggedSetCount, 4)
    }

    func testRealWriteErrorIsReported() async throws {
        Store.writer.sync {}  // The daily copy made on opening.
        try FileManager.default.removeItem(at: dir)
        let failed = await store.finish()
        XCTAssertNil(failed)
        XCTAssertEqual(store.active, live)
    }

    // MARK: Changes while the write is under way

    /// Starts `work` with a slow write and returns once that write is under way.
    private func during(_ work: @escaping @MainActor () async -> Bool) async -> Task<Bool, Never> {
        store.commitDelay = 0.4
        let task = Task { await work() }
        while !store.committing { await Task.yield() }
        return task
    }

    /// Lets queued writes land. No flush: that would hide a change that nobody saves.
    private func landed() async throws {
        // A finished write can start the next one: let each round reach the end of the queue.
        for _ in 0..<4 {
            try await Task.sleep(for: .milliseconds(50))
            Store.writer.sync {}
        }
    }

    func testChangeWhileFinishingNeverBringsTheWorkoutBack() async throws {
        let task = await during { await self.store.finish() != nil }
        store.selectedExerciseID = live.exercises[1].id
        store.settings.weeklyGoal = 6
        store.flushSave(wait: false)
        let ok = await task.value
        XCTAssertTrue(ok)
        try await landed()
        let snap = try onDisk()
        XCTAssertNil(snap.active)
        XCTAssertEqual(snap.finished.map(\.id), [live.id])
        XCTAssertEqual(snap.settings.weeklyGoal, 6, "saved after the workout")
    }

    /// The app goes to the background while it finishes, and is killed there.
    func testLeavingWhileFinishingWritesEverythingBeforeItReturns() async throws {
        let task = await during { await self.store.finish() != nil }
        store.settings.weeklyGoal = 6
        store.flushSave(wait: true)
        let snap = try onDisk()
        XCTAssertNil(snap.active)
        XCTAssertEqual(snap.finished.map(\.id), [live.id])
        XCTAssertEqual(snap.settings.weeklyGoal, 6)
        let ok = await task.value
        XCTAssertTrue(ok)
        XCTAssertEqual(store.finished.map(\.id), [live.id])
        XCTAssertNil(store.active)
        XCTAssertFalse(store.committing)
    }

    func testLeavingWhileFinishingFailsKeepsTheWorkoutAndTheChanges() async throws {
        store.settings.restSeconds = 75
        store.failCommits = 1
        let task = await during { await self.store.finish() != nil }
        store.settings.weeklyGoal = 6
        store.flushSave(wait: true)
        let snap = try onDisk()
        XCTAssertEqual(snap.active, live)
        XCTAssertTrue(snap.finished.isEmpty)
        XCTAssertEqual(snap.settings.weeklyGoal, 6)
        XCTAssertEqual(snap.settings.restSeconds, 75, "changed just before")
        let ok = await task.value
        XCTAssertFalse(ok)
        XCTAssertEqual(store.active, live)
    }

    func testFailedFinishStillSavesWhatChanged() async throws {
        store.failCommits = 1
        let task = await during { await self.store.finish() != nil }
        store.settings.weeklyGoal = 6
        store.flushSave(wait: false)
        let ok = await task.value
        XCTAssertFalse(ok)
        try await landed()
        XCTAssertEqual(try onDisk().active, live)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 6)
    }

    /// A setting saved from its sheet, while another setting changes and the app is left.
    func testChangeDuringASettingsWrite() async throws {
        let task = await during { await self.store.change { $0.settings.weeklyGoal = 5 } }
        store.settings.restSeconds = 150
        store.flushSave(wait: true)
        XCTAssertEqual(store.settings.weeklyGoal, 5)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 5)
        XCTAssertEqual(try onDisk().settings.restSeconds, 150)
        let ok = await task.value
        XCTAssertTrue(ok)
        XCTAssertEqual(store.settings.restSeconds, 150)
    }

    func testChangeDuringTheOtherWrites() async throws {
        let t = Template(name: "Lower Body", items: [TemplateItem(exerciseName: "Squat", sets: 3)])
        var task = await during { await self.store.changeTemplates { $0.append(t) } }
        store.settings.weeklyGoal = 5
        store.flushSave(wait: false)
        var ok = await task.value
        XCTAssertTrue(ok)
        try await landed()
        XCTAssertEqual(try onDisk().templates.map(\.id), [t.id])
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 5)

        task = await during { await self.store.replace(name: "Lower Body", items: t.items) }
        store.settings.weeklyGoal = 6
        store.flushSave(wait: false)
        ok = await task.value
        XCTAssertTrue(ok)
        try await landed()
        XCTAssertEqual(try onDisk().active?.name, "Lower Body")
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 6)

        task = await during { await self.store.discard() }
        store.settings.weeklyGoal = 7
        store.flushSave(wait: false)
        ok = await task.value
        XCTAssertTrue(ok)
        try await landed()
        XCTAssertNil(try onDisk().active)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 7)
    }

    // MARK: One disk-first change after another

    /// Starts `work` while another write is under way and returns once it has asked for its turn.
    private func then<T: Sendable>(_ work: @escaping @MainActor () async -> T) async -> Task<T, Never> {
        let task = Task { await work() }
        for _ in 0..<20 { await Task.yield() }
        return task
    }

    func testTwoSettingsChangesAreBothSaved() async throws {
        let first = await during { await self.store.changeSettings { $0.weeklyGoal = 5 } }
        let second = await then { await self.store.changeSettings { $0.restSeconds = 75 } }
        let ok = await (first.value, second.value)
        XCTAssertTrue(ok.0)
        XCTAssertTrue(ok.1)
        try await landed()
        for s in [try onDisk().settings, store.settings] {
            XCTAssertEqual(s.weeklyGoal, 5)
            XCTAssertEqual(s.restSeconds, 75)
        }
    }

    func testSettingChangedWhileFinishing() async throws {
        let first = await during { await self.store.finish() != nil }
        let second = await then { await self.store.changeSettings { $0.weeklyGoal = 6 } }
        let ok = await (first.value, second.value)
        XCTAssertTrue(ok.0)
        XCTAssertTrue(ok.1)
        try await landed()
        let snap = try onDisk()
        XCTAssertNil(snap.active)
        XCTAssertEqual(snap.finished.map(\.id), [live.id])
        XCTAssertEqual(snap.settings.weeklyGoal, 6)
    }

    func testDoubleFinishStoresTheWorkoutOnce() async throws {
        let first = await during { await self.store.finish() != nil }
        let second = await then { await self.store.finish() }
        let ok = await first.value, again = await second.value
        XCTAssertTrue(ok)
        XCTAssertEqual(again, store.finished.first, "it is saved, so not reported as failed")
        try await landed()
        XCTAssertEqual(try onDisk().finished.map(\.id), [live.id])
        XCTAssertEqual(store.finished.count, 1)
    }

    func testWaitingFinishLeavesAnotherWorkoutAlone() async throws {
        let items = [TemplateItem(exerciseName: "Squat", sets: 3)]
        let first = await during { await self.store.replace(name: "Lower Body", items: items) }
        let second = await then { await self.store.finish() }
        let third = await then { await self.store.replace(name: "Full Body", items: items) }
        let ok = await first.value, finished = await second.value, replaced = await third.value
        XCTAssertTrue(ok)
        XCTAssertNil(finished)
        XCTAssertFalse(replaced, "the workout it asked about has gone")
        try await landed()
        XCTAssertEqual(store.active?.name, "Lower Body")
        XCTAssertEqual(try onDisk().active?.name, "Lower Body")
        XCTAssertTrue(try onDisk().finished.isEmpty)
    }

    func testWaitingDiscardAndReplaceKeepAFinishedWorkout() async throws {
        let first = await during { await self.store.finish() != nil }
        let second = await then { await self.store.discard() }
        let third = await then { await self.store.replace(name: "Lower Body", items: [TemplateItem(exerciseName: "Squat", sets: 3)]) }
        let ok = await (first.value, second.value, third.value)
        XCTAssertTrue(ok.0)
        XCTAssertTrue(ok.1, "nothing left to discard")
        XCTAssertTrue(ok.2, "nothing left to replace, so it simply starts")
        try await landed()
        XCTAssertEqual(try onDisk().finished.map(\.id), [live.id])
        XCTAssertEqual(try onDisk().active?.name, "Lower Body")
    }

    func testSecondChangeRunsWhenTheFirstFails() async throws {
        store.failCommits = 1
        let first = await during { await self.store.finish() != nil }
        let second = await then { await self.store.changeSettings { $0.weeklyGoal = 6 } }
        let ok = await (first.value, second.value)
        XCTAssertFalse(ok.0)
        XCTAssertTrue(ok.1)
        try await landed()
        XCTAssertEqual(store.active, live)
        XCTAssertEqual(try onDisk().active, live)
        XCTAssertTrue(try onDisk().finished.isEmpty)
        XCTAssertEqual(try onDisk().settings.weeklyGoal, 6)
    }

    /// Killed in the background right after: neither the change being written nor the waiting ones are lost.
    func testLeavingWritesTheWaitingChangesToo() async throws {
        let first = await during { await self.store.changeSettings { $0.weeklyGoal = 5 } }
        let second = await then { await self.store.finish() != nil }
        let third = await then { await self.store.changeSettings { $0.restSeconds = 75 } }
        store.flushSave(wait: true)
        let snap = try onDisk()
        XCTAssertEqual(snap.settings.weeklyGoal, 5)
        XCTAssertEqual(snap.settings.restSeconds, 75)
        XCTAssertNil(snap.active)
        XCTAssertEqual(snap.finished.map(\.id), [live.id])
        let ok = await (first.value, second.value, third.value)
        XCTAssertTrue(ok.0 && ok.1 && ok.2)
        XCTAssertFalse(store.committing)
    }

    /// What was checked before the wait is checked again after it.
    func testWaitingEditsCheckAgain() async throws {
        let mine = ExerciseInfo(name: "Sled drag", logType: .weightReps)
        let made = await during { await self.store.createExercise(mine) }
        let twice = await then { await self.store.createExercise(mine) }
        let ok = await (made.value, twice.value)
        XCTAssertTrue(ok.0)
        XCTAssertFalse(ok.1, "the name is taken by now")
        XCTAssertEqual(store.customExercises.map(\.name), ["Sled drag"])
        XCTAssertNotNil(store.existingExercise(mine.name), "the form says so instead of offering Retry")
        store.failCommits = 1
        let unsaved = await store.createExercise(ExerciseInfo(name: "Tyre flip"))
        XCTAssertFalse(unsaved)
        XCTAssertNil(store.existingExercise("Tyre flip"), "a failed write does offer Retry")

        let done = await store.finish()
        var edited = try XCTUnwrap(done)
        edited.name = "Renamed"
        store.failCommits = 1
        let notWritten = await store.saveEdited(edited)
        XCTAssertFalse(notWritten)
        XCTAssertNotNil(store.workout(edited.id), "still there, so Retry can work")
        let removed = await during { await self.store.removeWorkout(edited.id) }
        let saved = await then { [edited] in await self.store.saveEdited(edited) }
        let end = await (removed.value, saved.value)
        XCTAssertTrue(end.0)
        XCTAssertFalse(end.1, "the workout has gone")
        XCTAssertNil(store.workout(edited.id), "the editor says so instead of offering Retry")
        XCTAssertTrue(store.finished.isEmpty)
    }

    func testDiscardWritesFirst() async throws {
        store.failCommits = 1
        let first = await store.discard()
        XCTAssertFalse(first)
        XCTAssertEqual(store.active, live)
        let second = await store.discard()
        XCTAssertTrue(second)
        XCTAssertNil(store.active)
        XCTAssertNil(try onDisk().active)
        XCTAssertTrue(try onDisk().finished.isEmpty)
    }

    func testStartingAnotherWorkoutAsksAndReplacesInOneWrite() async throws {
        let lower = Template(name: "Lower Body", items: [TemplateItem(exerciseName: "Squat", sets: 3)])
        store.start(lower)
        XCTAssertEqual(store.active, live, "nothing changes before the answer")
        guard case .replace(let name, let items)? = store.ending else { return XCTFail("should ask") }
        store.failCommits = 1
        let failed = await store.replace(name: name, items: items)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.active, live)
        let ok = await store.replace(name: name, items: items)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.active?.name, "Lower Body")
        XCTAssertEqual(store.active?.exercises.first?.sets.count, 3)
        XCTAssertEqual(try onDisk().active?.id, store.active?.id)
        XCTAssertTrue(store.finished.isEmpty)
    }

    func testMarkIncompleteAndUndo() async throws {
        let ex = live.exercises[0]
        var was = ex.sets[2]
        was.loggedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        store.updateSet(ex.id, was.id) { $0 = was }
        store.rest.askedPermission = true
        store.rest.start(seconds: 90, anchor: was.id)
        let end = store.rest.endDate
        let saved = store.rest.saved(for: was.id)

        store.markIncomplete(ex.id, was.id)
        XCTAssertEqual(store.set(ex.id, was.id)?.done, false)
        XCTAssertEqual(store.set(ex.id, was.id)?.reps, 6)
        XCTAssertFalse(store.rest.isActive)

        store.markLogged(ex.id, again: was)
        store.rest.restore(saved)
        XCTAssertEqual(store.set(ex.id, was.id), was)
        XCTAssertEqual(store.rest.endDate, end, "the same end, not a new rest")
        store.rest.skip()

        // Another set's rest is left alone.
        store.rest.start(seconds: 90, anchor: ex.sets[0].id)
        store.markIncomplete(ex.id, was.id)
        XCTAssertTrue(store.rest.isActive)
        store.rest.skip()
    }

    func testSkippedSetIsNeitherLoggedNorNext() async throws {
        let row = live.exercises[1], left = row.sets[1]
        store.selectedExerciseID = row.id
        XCTAssertEqual(store.nextSet(in: store.active!)?.setID, left.id)
        store.setSkipped(row.id, left.id, true)
        XCTAssertEqual(store.nextSet(in: store.active!)?.exID, live.exercises[2].id)
        XCTAssertEqual(store.active?.plannedSetCount, 6, "stays in the plan")
        XCTAssertEqual(store.active?.loggedSetCount, 4)
        store.setSkipped(live.exercises[0].id, live.exercises[0].sets[0].id, true)
        XCTAssertEqual(store.active?.exercises[0], live.exercises[0], "a logged set can't be skipped")
        let saved = await store.finish()
        XCTAssertEqual(saved?.loggedSetCount, 4)
    }

    func testRestartComesBackToTheSamePlace() throws {
        let row = live.exercises[1]
        store.selectedExerciseID = row.id
        store.pickedSet = SetRef(exID: row.id, setID: row.sets[1].id)
        store.setSkipped(live.exercises[2].id, live.exercises[2].sets[0].id, true)
        store.rest.askedPermission = true
        store.rest.start(seconds: 90, anchor: row.sets[0].id)
        store.rest.togglePause()
        let left = try XCTUnwrap(store.rest.pausedRemaining)
        store.flushSave()

        let again = Store(file: file)
        XCTAssertTrue(again.offerResume)
        XCTAssertEqual(again.active, store.active)
        XCTAssertEqual(again.nextSet(in: again.active!), store.pickedSet)
        XCTAssertEqual(again.rest.pausedRemaining, left)
        again.rest.skip()
        store.rest.skip()
    }

    func testAnUnreadablePlaceDoesNotRefuseTheFile() throws {
        store.flushSave()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["live"] = ["set": "nonsense", "rest": 5]
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        let snap = try onDisk()
        XCTAssertNil(snap.live)
        XCTAssertEqual(snap.active, live)
    }

    func testCorrectingALoggedSetChangesOnlyThatValue() throws {
        let ex = live.exercises[0], set = ex.sets[2]
        var d = SetDraft(set, type: .weightReps, unit: .lb)
        d.type("0", in: .reps)
        XCTAssertNotNil(d.problem)
        store.flushSave()
        XCTAssertEqual(try onDisk().active, live, "a draft never reaches the file")
        d.type("5", in: .reps)
        store.updateSet(ex.id, set.id) { d.apply(to: &$0) }
        var want = live!
        want.exercises[0].sets[2].reps = 5
        XCTAssertEqual(store.active, want)
        XCTAssertEqual(store.active?.loggedSetCount, 4)
    }
}
