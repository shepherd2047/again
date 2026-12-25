import XCTest
@testable import Again

/// One source for what history says (docs/data-rules.md, rules 6-8): "last time", records and sums are
/// the same on every screen, leave samples out once there is a real workout, and follow every change.
@MainActor
final class HistoryNumbersTests: XCTestCase {
    private var dir: URL!
    private var store: Store!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("numbers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = SaveFile(directory: dir)
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: []))
        store = Store(file: file)
    }

    override func tearDown() async throws {
        store = nil
        try? FileManager.default.removeItem(at: dir)
    }

    private func sets(_ kg: Double?, _ reps: Int...) -> [SetEntry] { reps.map { SetEntry(weightKg: kg, reps: $0, done: true) } }

    private func workout(_ name: String, hoursAgo: Double, _ exercises: [(String, [SetEntry])], sample: Bool? = nil) -> Workout {
        let start = Date.now.addingTimeInterval(-hoursAgo * 3600)
        return Workout(name: name, start: start, end: start.addingTimeInterval(1800),
                       exercises: exercises.map { ExerciseEntry(name: $0.0, sets: $0.1) }, sample: sample)
    }

    private func finish() async throws -> Workout {
        let done = await store.finish()
        return try XCTUnwrap(done)
    }

    // MARK: Last time

    func testAnAliasHasTheSameLastTimeLiveInTheSummaryAndInHistory() async throws {
        store.finished = [workout("Push", hoursAgo: 48, [("Flat bench press", sets(60, 5, 5))])]
        store.active = workout("Push", hoursAgo: 1, [("Bench press", sets(60, 6, 7))])
        let live = store.lastSets(for: "Bench press")
        XCTAssertEqual(live, store.finished[0].exercises[0].sets)
        let w = try await finish()
        XCTAssertEqual(store.earlierSets("Bench press", before: w), live)
        XCTAssertEqual(store.repGain(w), RepGain(name: "Bench press", weightKg: 60, sets: 2, reps: 13, last: 10))
    }

    func testAnExerciseListedTwiceIsOneEverywhere() async throws {
        store.finished = [workout("Push", hoursAgo: 48, [
            ("Bench press", sets(60, 5, 5)), ("Barbell row", sets(50, 8)), ("Bench press", sets(50, 10, 10))])]
        store.active = Workout(name: "Push", start: .now.addingTimeInterval(-600),
                               exercises: [ExerciseEntry(name: "Bench press", sets: (0..<4).map { _ in SetEntry() })])
        let ex = store.active!.exercises[0]
        let live = store.lastSets(for: "Bench press")
        XCTAssertEqual(live.map(\.weightKg), [60, 60, 50, 50])
        XCTAssertEqual(live.map(\.reps), [5, 5, 10, 10])
        // Set 3 logs what stands beside it: 50 x 10, not the set above.
        XCTAssertTrue(store.toggleDone(ex.id, ex.sets[2].id))
        XCTAssertEqual(store.active?.exercises[0].sets[2].weightKg, 50)
        XCTAssertEqual(store.active?.exercises[0].sets[2].reps, 10)
        let w = try await finish()
        XCTAssertEqual(store.earlierSets("Bench press", before: w), live)
        XCTAssertEqual(store.sessions("Bench press").map(\.sets.count), [4, 1])
    }

    func testTheSummaryFollowsTheSameNameSetting() async throws {
        store.finished = [workout("Push", hoursAgo: 72, [("Bench press", sets(60, 5, 5))]),
                          workout("Full body", hoursAgo: 48, [("Bench press", sets(60, 8, 8))])]
        store.active = workout("PUSH", hoursAgo: 1, [("Bench press", sets(60, 6, 6))])
        for (mode, last) in [(LastTimeMode.any, 16), (.sameName, 10)] {
            store.settings.lastTime = mode
            XCTAssertEqual(store.lastSets(for: "Bench press").compactMap(\.reps).reduce(0, +), last)
        }
        let w = try await finish()
        XCTAssertEqual(store.repGain(w)?.last, 10)
        store.settings.lastTime = .any
        XCTAssertEqual(store.repGain(w)?.last, 16)
        store.settings.lastTime = .sameName
        var other = w
        other.name = "Pull"
        XCTAssertNil(store.repGain(other), "no earlier workout by that name")
    }

    func testASampleIsNeverLastTimeOnceThereIsARealWorkout() {
        let sample = workout("Lower", hoursAgo: 24, [("Leg press", sets(160, 10, 10, 10))], sample: true)
        store.finished = [sample]
        store.active = Workout(name: "Legs", start: .now.addingTimeInterval(-600),
                               exercises: [ExerciseEntry(name: "Leg press", sets: [SetEntry(), SetEntry()])])
        let ex = store.active!.exercises[0]
        let cache = LiveHistoryCache()
        XCTAssertEqual(store.lastSets(for: "Leg press"), sample.exercises[0].sets, "samples alone still show how it works")
        XCTAssertEqual(cache.entry("Leg press", store: store).last.count, 3)

        store.finished.append(workout("Mine", hoursAgo: 48, [("Bench press", sets(60, 5))]))
        XCTAssertEqual(store.lastSets(for: "Leg press"), [])
        XCTAssertEqual(cache.entry("Leg press", store: store).last, [])
        XCTAssertFalse(store.toggleDone(ex.id, ex.sets[0].id), "nothing to log: a sample value is not filled in")
        XCTAssertEqual(store.active?.exercises[0].sets[0], ex.sets[0])
    }

    func testEditingAndDeletingHistoryReachTheLiveWorkout() async {
        let old = workout("Push", hoursAgo: 72, [("Bench press", sets(55, 5))])
        var last = workout("Push", hoursAgo: 48, [("Bench press", sets(60, 5))])
        store.finished = [old, last]
        store.active = workout("Push", hoursAgo: 1, [("Bench press", sets(65, 5))])
        let cache = LiveHistoryCache()
        let kg = { cache.entry("Bench press", store: self.store).last.first?.weightKg }
        XCTAssertEqual(kg(), 60)
        XCTAssertEqual(cache.records(store.active!, store: store).count, 1)
        last.exercises[0].sets[0].weightKg = 70
        let edited = await store.saveEdited(last)
        XCTAssertTrue(edited)
        XCTAssertEqual(kg(), 70)
        XCTAssertEqual(cache.records(store.active!, store: store).count, 0, "65 no longer beats it")
        let removed = await store.removeWorkout(last.id)
        XCTAssertTrue(removed)
        XCTAssertEqual(kg(), 55)
        XCTAssertEqual(cache.records(store.active!, store: store).count, 1)
    }

    // MARK: Records

    func testTheLiveRecordCountIsTheCountAfterFinish() async throws {
        store.finished = [workout("Push", hoursAgo: 48, [("Bench press", sets(100, 5)), ("Barbell row", sets(60, 8))])]
        // The same lift twice, once by its alias: 122.5 and 121 estimated, both above 116.7.
        store.active = workout("Push", hoursAgo: 1, [
            ("Bench press", sets(105, 5)), ("Barbell row", sets(65, 8)), ("Flat bench press", sets(110, 3))])
        let live = LiveHistoryCache().records(store.active!, store: store)
        XCTAssertEqual(live, [store.active!.exercises[0].sets[0].id, store.active!.exercises[1].sets[0].id])
        let w = try await finish()
        XCTAssertEqual(store.prSetIDs(w), live)
        XCTAssertEqual(store.recentRecords(limit: 5).map(\.name), ["Bench press", "Barbell row"])
    }

    func testLiveRecordsMatchHistoryOnRepeatedExercises() {
        let history = SyntheticHistory.make().sorted { $0.start < $1.start }
        let key = Store.exerciseKeys([])
        let twice = history.indices.filter { Set(history[$0].exercises.map { key($0.name) }).count < history[$0].exercises.count }
        XCTAssertGreaterThan(twice.count, 20)
        var records = 0
        for i in twice.prefix(20) {
            store.finished = Array(history[..<i])
            let live = LiveHistoryCache().records(history[i], store: store)
            store.finished.append(history[i])
            XCTAssertEqual(live, store.prSetIDs(history[i]))
            records += live.count
        }
        XCTAssertGreaterThan(records, 0)
    }

    // MARK: Sums

    private func mixed() {
        store.finished = [
            workout("Upper A", hoursAgo: 0.3, [("Leg press", sets(160, 10, 10, 10))], sample: true),
            workout("Upper A", hoursAgo: 0.2, [("Bench press", sets(80, 8, 8))], sample: true),
            workout("Mine", hoursAgo: 0.4, [("Bench press", sets(60, 5))])]
    }

    func testStatisticsLeaveSamplesOutAndHistoryListsThem() {
        mixed()
        XCTAssertEqual(store.weekSummaries(6).map(\.workouts).reduce(0, +), 1)
        XCTAssertEqual(store.weekSummaries(6).map(\.volumeKg).reduce(0, +), 300)
        XCTAssertEqual(store.bodyPartSets(days: 30).map(\.sets), [1])
        XCTAssertEqual(store.trainedExercises.map(\.name), ["Bench press"])
        XCTAssertEqual(store.latestExercise, "Bench press")
        XCTAssertEqual(store.sessions("Bench press").map(\.sets.count), [1])
        XCTAssertTrue(store.sessions("Leg press").isEmpty)
        XCTAssertEqual(store.recentSessions().map(\.workout.name), ["Mine"])
        XCTAssertEqual(store.upNext()?.template.name, "Mine")
        XCTAssertEqual(HistoryDays.group(store.finished).values.map(\.count).reduce(0, +), 3)

        store.finished.removeLast()
        XCTAssertEqual(store.weekSummaries(6).map(\.workouts).reduce(0, +), 2, "samples alone count")
        XCTAssertEqual(store.bodyPartSets(days: 30).map(\.sets), [3, 2])
        XCTAssertEqual(store.trainedExercises.count, 2)
    }

    func testSumsAreKeptUntilHistoryChanges() async {
        mixed()
        let mine = store.finished[2]
        let numbers = { (self.store.weekSummaries(6).map(\.sets).reduce(0, +), self.store.bodyPartSets(days: 30).first?.sets) }
        XCTAssertEqual(numbers().0, 1)
        let kept = store.stats
        _ = (numbers(), store.upNext(), store.latestExercise, store.trainedExercises)
        XCTAssertTrue(kept === store.stats, "drawing again works nothing out")

        var edit = mine
        edit.exercises[0].sets += sets(60, 5, 5)
        let edited = await store.saveEdited(edit)
        XCTAssertTrue(edited)
        XCTAssertFalse(kept === store.stats)
        XCTAssertEqual(numbers().0, 3)
        XCTAssertEqual(numbers().1, 3)

        let removed = await store.removeWorkout(mine.id)
        XCTAssertTrue(removed)
        XCTAssertEqual(numbers().0, 5, "only samples left")
        let cleared = await store.clearSamples()
        XCTAssertTrue(cleared)
        XCTAssertEqual(numbers().0, 0)
        XCTAssertNil(numbers().1)
        XCTAssertNil(store.latestExercise)
        XCTAssertTrue(store.trainedExercises.isEmpty)
        XCTAssertNil(store.upNext())
    }

    func testTimeOnTwoAndAHalfYears() {
        store.finished = SyntheticHistory.make()
        let draw = { _ = (self.store.upNext(), self.store.weekSummaries(6), self.store.bodyPartSets(days: 30),
                          self.store.trainedExercises, self.store.latestExercise, self.store.recentRecords(limit: 1)) }
        let clock = ContinuousClock()
        let first = clock.measure(draw), again = clock.measure { for _ in 0..<100 { draw() } }
        print("history numbers: first \(first), then 100 times \(again)")
        XCTAssertLessThan(again / 100, first / 4)
    }
}
