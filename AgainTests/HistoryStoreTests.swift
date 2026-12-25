import XCTest
@testable import Again

/// Finished workouts and custom exercises change on disk first (design H11, F10-F12, A09). Uses its own folder.
@MainActor
final class HistoryStoreTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private let cal = Calendar.current
    private var morning: Workout!
    private var evening: Workout!
    private var earlier: Workout!

    private func workout(_ name: String, day: Int, hour: Int, kg: Double, reps: Int) -> Workout {
        let start = cal.date(from: DateComponents(year: 2025, month: 12, day: day, hour: hour))!
        return Workout(name: name, start: start, end: start.addingTimeInterval(1800),
                       exercises: [ExerciseEntry(name: "Bench press", sets: [SetEntry(weightKg: kg, reps: reps, done: true)])])
    }

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("history-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        earlier = workout("Upper Body", day: 12, hour: 8, kg: 60, reps: 5)
        morning = workout("Upper Body", day: 15, hour: 7, kg: 60, reps: 5)
        evening = workout("Upper Body", day: 15, hour: 18, kg: 62.5, reps: 5)
        try file.write(Store.Snapshot(finished: [earlier, morning, evening], active: nil, settings: Settings(),
                                      templates: [], customExercises: []))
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

    func testAFailedSaveChangesNothingAndRetryKeepsTheId() async throws {
        var edit = WorkoutEdit(morning)
        edit.workout.name = "Morning"
        store.failCommits = 1
        let failed = await store.saveEdited(edit.result)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.finished, [earlier, morning, evening])
        XCTAssertEqual(try onDisk().finished, [earlier, morning, evening])
        XCTAssertEqual(edit.workout.name, "Morning", "the draft is still there to retry")
        let ok = await store.saveEdited(edit.result)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.finished.map(\.id), [earlier.id, morning.id, evening.id])
        XCTAssertEqual(store.workout(morning.id)?.name, "Morning")
        XCTAssertEqual(try onDisk().finished, store.finished)
    }

    func testDeletingOneOfTwoOnADayLeavesTheOther() async throws {
        store.failCommits = 1
        let failed = await store.removeWorkout(morning.id)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.finished.count, 3)
        let ok = await store.removeWorkout(morning.id)
        XCTAssertTrue(ok)
        let day = cal.startOfDay(for: morning.start)
        XCTAssertEqual(HistoryDays.group(store.finished)[day]?.map(\.id), [evening.id])
        XCTAssertEqual(try onDisk().finished, [earlier, evening])
    }

    func testEditingRecalculatesRecordsAndOrderAndStartsNoRest() async throws {
        XCTAssertEqual(store.prSetIDs(evening), [evening.exercises[0].sets[0].id])
        store.begin(name: "Live", items: [("Squat", 3)])
        let live = store.active
        var edit = WorkoutEdit(morning)
        edit.workout.exercises[0].sets[0].weightKg = 70
        let ok = await store.saveEdited(edit.result)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.prCount(store.workout(morning.id)!), 1)
        XCTAssertEqual(store.prCount(evening), 0, "no longer better than the morning")
        XCTAssertEqual(store.active, live)
        XCTAssertFalse(store.rest.isActive)
        // Moved behind the evening.
        edit.workout.start = evening.start.addingTimeInterval(7200)
        edit.workout.end = evening.start.addingTimeInterval(9000)
        let moved = await store.saveEdited(edit.result)
        XCTAssertTrue(moved)
        XCTAssertEqual(store.historyNewestFirst.map(\.id), [morning.id, evening.id, earlier.id])
    }

    func testLastTimeIsTheWorkoutBeforeNeverALaterOne() {
        XCTAssertEqual(store.earlierSets("Bench press", before: evening), morning.exercises[0].sets)
        XCTAssertEqual(store.earlierSets("Bench press", before: morning), earlier.exercises[0].sets)
        XCTAssertEqual(store.earlierSets("Bench press", before: earlier), [])
    }

    func testASavedTemplateCountsLoggedSetsAndIsNumbered() async throws {
        var w = morning!
        w.exercises[0].sets.append(SetEntry())
        let a = await store.addTemplate(from: w), b = await store.addTemplate(from: w)
        XCTAssertEqual(a?.name, "Upper Body")
        XCTAssertEqual(b?.name, "Upper Body 2")
        XCTAssertEqual(a?.items.map(\.sets), [1])
        XCTAssertEqual(try onDisk().templates.count, 2)
    }

    func testNoSecondExerciseWithTheSameName() async throws {
        for taken in ["Bench press", " BENCH  PRESS ", "benchpress", "Flat bench press"] {
            XCTAssertEqual(store.existingExercise(taken)?.name, "Bench press", taken)
            let ok = await store.createExercise(ExerciseInfo(name: taken))
            XCTAssertFalse(ok)
        }
        store.failCommits = 1
        let new = ExerciseInfo(name: " Demo carry ", bodyPart: .core, equipment: .dumbbell, logType: .distanceDuration)
        let failed = await store.createExercise(new)
        XCTAssertFalse(failed)
        XCTAssertTrue(store.customExercises.isEmpty)
        let ok = await store.createExercise(new)
        XCTAssertTrue(ok)
        let again = await store.createExercise(ExerciseInfo(name: "demo CARRY"))
        XCTAssertFalse(again)
        XCTAssertEqual(store.logType("Demo carry"), .distanceDuration)
        XCTAssertEqual(try onDisk().customExercises.map(\.name), ["Demo carry"])
        XCTAssertEqual(try onDisk().customExercises.first?.logType, .distanceDuration)
    }

    func testANameOnlyInHistoryCanBeCreatedAndGetsItsHistory() async throws {
        var w = workout("Core", day: 10, hour: 9, kg: 20, reps: 5)
        w.exercises[0].name = "Demo Carry"
        store.finished.append(w)
        XCTAssertNil(store.existingExercise("demo carry"))
        let ok = await store.createExercise(ExerciseInfo(name: "democarry", bodyPart: .core, logType: .weightedBodyweight))
        XCTAssertTrue(ok)
        XCTAssertEqual(store.customExercises.map(\.name), ["Demo Carry"], "spelled as in the history it takes over")
        XCTAssertEqual(store.logType("Demo Carry"), .weightedBodyweight)
        XCTAssertEqual(store.allExercises.filter { $0.name.lowercased().contains("carry") && $0.bodyPart == .core && $0.id == "demo carry" }.count, 1)
        XCTAssertEqual(store.earlierSets("demo carry", before: evening), w.exercises[0].sets)
        let again = await store.createExercise(ExerciseInfo(name: "Demo Carry"))
        XCTAssertFalse(again)
    }

    func testAddAllLeavesOutWhatIsAlreadyThere() {
        let session = ["Bench press", "Barbell row", "Squat"]
        XCTAssertEqual(store.missing(session, from: ["BENCH PRESS"]), ["Barbell row", "Squat"])
        XCTAssertEqual(store.missing(session, from: ["flat bench press", "squat"]), ["Barbell row"], "an alias is the same exercise")
        XCTAssertEqual(store.missing(session, from: []), session)
        XCTAssertEqual(store.missing(session, from: session), [])
    }

    func testAReadOnlyStoreGivesAReasonAndChangesNothing() async throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["schemaVersion"] = SaveFile.currentVersion + 1
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: file.url)
        store = Store(file: file)
        XCTAssertNotNil(store.readOnlyReason)
        var edit = WorkoutEdit(morning)
        edit.workout.name = "Morning"
        let edited = await store.saveEdited(edit.result)
        let removed = await store.removeWorkout(morning.id)
        let template = await store.addTemplate(from: morning)
        let created = await store.createExercise(ExerciseInfo(name: "Demo carry"))
        XCTAssertFalse(edited || removed || created)
        XCTAssertNil(template)
        XCTAssertEqual(store.finished, [earlier, morning, evening])
        XCTAssertTrue(store.templates.isEmpty && store.customExercises.isEmpty)
        XCTAssertEqual(try Data(contentsOf: file.url), data)
    }

    func testSearchFindsNamesAliasesAndEquipmentWithinBothFilters() {
        let names = { (q: String, b: BodyPart?, e: Equipment?) in self.store.searchExercises(q, bodyPart: b, equipment: e).map(\.name) }
        XCTAssertEqual(names("BENCH press", nil, nil).first, "Bench press")
        XCTAssertTrue(names("bent over", nil, nil).contains("Barbell row"))
        XCTAssertTrue(names("dumbbell press", nil, nil).contains("Incline dumbbell press"))
        let chest = store.searchExercises("", bodyPart: .chest, equipment: .barbell)
        XCTAssertFalse(chest.isEmpty)
        XCTAssertTrue(chest.allSatisfy { $0.bodyPart == .chest && $0.equipment == .barbell })
        XCTAssertTrue(names("zzz", nil, nil).isEmpty)
    }

    func testRecentWorkoutsAreNewestFirstWithEachExerciseOnce() {
        XCTAssertEqual(store.recentSessions().map(\.id), [evening.id, morning.id, earlier.id])
        XCTAssertEqual(store.recentExercises(), ["Bench press"])
    }
}
