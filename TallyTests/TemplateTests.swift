import XCTest
@testable import Tally

/// Templates are written before the editor closes (design T05-T09, F03), and the summary compares
/// only like with like (E07, E08). Uses its own folder.
@MainActor
final class TemplateTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!
    private var store: Store!
    private let upper = Template(name: "Upper Body", items: [TemplateItem(exerciseName: "Bench press", sets: 3)])

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("templates-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [upper], customExercises: []))
        store = Store(file: file)
    }

    override func tearDown() async throws {
        store = nil
        try? FileManager.default.removeItem(at: dir)
    }

    private func onDisk() throws -> [Template] {
        guard case .loaded(let s) = file.load() else { throw CocoaError(.fileReadUnknown) }
        return s.templates
    }

    func testFailedSaveChangesNothingAndRetryKeepsTheId() async throws {
        var edited = upper
        edited.name = "Upper"
        edited.items.append(TemplateItem(exerciseName: "Barbell row", sets: 2))
        store.failCommits = 1
        let failed = await store.saveTemplate(edited)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.templates, [upper])
        XCTAssertEqual(try onDisk(), [upper])
        let ok = await store.saveTemplate(edited)
        XCTAssertTrue(ok)
        XCTAssertEqual(store.templates, [edited])
        XCTAssertEqual(try onDisk(), [edited])
    }

    /// The editor tells a template that has gone from a failed write by whether it is still there.
    func testSavingWaitsBehindADelete() async throws {
        var edited = upper
        edited.name = "Upper"
        let new = Template(name: "New", items: upper.items)
        store.commitDelay = 0.3
        let first = Task { await store.deleteTemplate(upper.id) }
        while !store.committing { await Task.yield() }
        let second = Task { [edited] in await store.saveTemplate(edited) }
        let third = Task { await store.saveTemplate(new, isNew: true) }
        let ok = await (first.value, second.value, third.value)
        XCTAssertTrue(ok.0)
        XCTAssertFalse(ok.1, "deleted by then, so not added again")
        XCTAssertTrue(ok.2)
        XCTAssertEqual(store.templates, [new])
        XCTAssertEqual(try onDisk(), [new])
    }

    func testDeletingATemplateLeavesTheLiveWorkout() async throws {
        store.start(upper)
        let live = try XCTUnwrap(store.active)
        XCTAssertNotEqual(live.exercises[0].id, upper.items[0].id)
        let ok = await store.deleteTemplate(upper.id)
        XCTAssertTrue(ok)
        XCTAssertTrue(try onDisk().isEmpty)
        XCTAssertEqual(store.active, live)
    }

    private func workout(_ daysAgo: Double, _ kg: Double, _ reps: [Int]) -> Workout {
        var w = Workout(name: "Upper Body", start: .now.addingTimeInterval(-daysAgo * 86400))
        w.end = w.start.addingTimeInterval(1700)
        w.exercises = [ExerciseEntry(name: "Bench press", sets: reps.map { SetEntry(weightKg: kg, reps: $0, done: true) })]
        return w
    }

    func testSummaryComparesOnlyTheSameWeightAndSets() {
        let now = workout(0, 60, [5, 5, 6])
        store.finished = [workout(14, 60, [9, 9, 9]), workout(7, 60, [5, 5, 5]), now]
        XCTAssertEqual(store.repGain(now), RepGain(name: "Bench press", weightKg: 60, sets: 3, reps: 16, last: 15))
        store.finished = [workout(14, 60, [5, 5, 5]), workout(7, 62.5, [5, 5, 5]), now]
        XCTAssertNil(store.repGain(now), "another weight last time")
        store.finished = [workout(7, 60, [5, 5]), now]
        XCTAssertNil(store.repGain(now), "another number of sets last time")
        store.finished = [now]
        XCTAssertNil(store.repGain(now), "never done before")
    }

    func testLineSaysARunAtOneWeightOnce() {
        let sets = [(60.0, 5), (60, 5), (62.5, 3)].map { SetEntry(weightKg: $0.0, reps: $0.1, done: true) }
        XCTAssertEqual(Lift.line(sets, .weightReps, .kg), "60 kg × 5, 5 · 62.5 kg × 3")
    }
}
