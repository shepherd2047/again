import XCTest
@testable import Again

/// What the training screen works out: the set it adds, the exercise it goes on with, the plates it draws,
/// and what VoiceOver is told.
@MainActor
final class TrainingScreenTests: XCTestCase {
    private var dir: URL!
    private var store: Store!
    private var said: [String] = []
    private let say = Speech.say

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("training-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = SaveFile(directory: dir)
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: []))
        store = Store(file: file)
        store.rest.askedPermission = true
        Speech.say = { [unowned self] in said.append($0) }
    }

    override func tearDown() async throws {
        store.rest.skip()
        store = nil
        Speech.say = say
        try? FileManager.default.removeItem(at: dir)
    }

    private func live(_ exercises: [(String, [SetEntry])]) -> [UUID] {
        store.active = Workout(name: "Live", start: .now.addingTimeInterval(-600),
                               exercises: exercises.map { ExerciseEntry(name: $0.0, sets: $0.1) })
        return store.active!.exercises.map(\.id)
    }

    private func past(_ name: String, _ sets: [SetEntry]) {
        var w = Workout(name: "Past", start: .now.addingTimeInterval(-86_400), exercises: [ExerciseEntry(name: name, sets: sets)])
        w.end = w.start.addingTimeInterval(1800)
        store.finished = [w]
    }

    private func added(_ id: UUID) throws -> SetEntry {
        store.addSet(id)
        return try XCTUnwrap(store.exercise(id)?.sets.last)
    }

    // MARK: Add set

    func testAddedSetRepeatsWhatTheLastOneShowsNotLastTimesNextSet() throws {
        past("Bench press", [60, 60, 40].map { SetEntry(weightKg: $0, reps: $0 == 40 ? 12 : 5, done: true) })
        let id = live([("Bench press", [SetEntry(), SetEntry()])])[0]
        let new = try added(id)
        XCTAssertEqual(new.weightKg, 60)
        XCTAssertEqual(new.reps, 5)
        XCTAssertFalse(new.done)
    }

    func testAddedSetLeavesOutTheMarkTheTimeAndTheRPE() throws {
        let done = SetEntry(weightKg: 80, reps: 8, rpe: 9, done: true, loggedAt: .now)
        let id = live([("Bench press", [done])])[0]
        let new = try added(id)
        XCTAssertEqual(new, SetEntry(id: new.id, weightKg: 80, reps: 8))
        XCTAssertNotEqual(new.id, done.id)
    }

    func testAddedSetCopiesTimeAndDistance() throws {
        past("Plank", [30, 45].map { SetEntry(seconds: $0, done: true) })
        let ids = live([("Plank", [SetEntry(seconds: 60, done: true)]),
                        ("Running", [SetEntry(seconds: 600, distanceM: 2000, done: true)]),
                        ("Push-up", [SetEntry(weightKg: 20, reps: 12, done: true)]),
                        ("Squat", [])])
        XCTAssertEqual(try added(ids[0]).seconds, 60)
        let run = try added(ids[1])
        XCTAssertEqual(run.seconds, 600)
        XCTAssertEqual(run.distanceM, 2000)
        XCTAssertNil(try added(ids[2]).weightKg, "a value the row does not show is not copied")
        let first = try added(ids[3])
        XCTAssertEqual(first, SetEntry(id: first.id))
    }

    // MARK: Next exercise

    func testTheNextExerciseIsTheNextInTheListWithSetsLeft() {
        let done = SetEntry(weightKg: 50, reps: 5, done: true)
        let ids = live([("Squat", [done]), ("Leg press", [SetEntry()]), ("Leg curl", [done, SetEntry()]),
                        ("Calf raise", [done]), ("Plank", [SetEntry(skipped: true)])])
        let w = store.active!
        XCTAssertEqual(store.upNext(after: ids[0], in: w), ids[1], "not the one already started")
        XCTAssertEqual(store.upNext(after: ids[1], in: w), ids[2])
        XCTAssertEqual(store.upNext(after: ids[2], in: w), ids[1], "round to the top, past done and skipped ones")
        XCTAssertEqual(store.upNext(after: ids[4], in: w), ids[1])
        store.selectedExerciseID = ids[0]
        XCTAssertEqual(store.nextSet(in: w)?.exID, ids[1])
        store.selectedExerciseID = ids[2]
        XCTAssertEqual(store.nextSet(in: w)?.exID, ids[2], "stays while it has sets left")
        XCTAssertNil(store.upNext(after: ids[0], in: Workout(name: "One", start: .now, exercises: [w.exercises[0]])))
    }

    // MARK: Plates

    /// Every total against sums tried plate by plate: one plate, two plates, and so on.
    func testPlatesAreExactForEveryTotal() {
        for (unit, step, top) in [(WeightUnit.kg, 0.25, 260.0), (.lb, 0.5, 505.0)] {
            let bar = BarbellLoad.barWeight(unit)
            let plates = (unit == .kg ? BarbellLoad.kgPlates : BarbellLoad.lbPlates).map { Int($0.weight * 100) }
            let most = Int((top - bar) / 2 * 100)
            var fewest = [0: 0], edge: Set<Int> = [0], n = 0
            while !edge.isEmpty {
                n += 1
                edge = Set(edge.flatMap { s in plates.map { s + $0 } }.filter { $0 <= most && fewest[$0] == nil })
                for s in edge { fewest[s] = n }
            }
            var exact = 0
            for total in stride(from: bar, through: top, by: step) {
                let side = (total - bar) / 2 * 100
                let need = side == side.rounded() ? fewest[Int(side)] : nil
                let got = BarbellLoad.perSide(unit.toKg(total), unit) ?? []
                let sum = got.reduce(0) { $0 + $1.weight }
                if let need {
                    exact += 1
                    XCTAssertEqual(bar + 2 * sum, total, accuracy: 0.0001, "\(total) \(unit.rawValue)")
                    // Heaviest first, as bars are loaded; only where that misses the total, the fewest that make it.
                    var rest = Int(side), usual: [Int] = []
                    for p in plates { while rest >= p { usual.append(p); rest -= p } }
                    if rest == 0 {
                        XCTAssertEqual(got.map { Int($0.weight * 100) }, usual, "\(total) \(unit.rawValue)")
                    } else {
                        XCTAssertEqual(got.count, need, "\(total) \(unit.rawValue)")
                    }
                    XCTAssertNil(BarbellLoad.problem(total, unit), "\(total) \(unit.rawValue)")
                } else {
                    XCTAssertLessThan(bar + 2 * sum, total)
                    XCTAssertEqual(BarbellLoad.problem(total, unit), "No exact plate match.", "\(total) \(unit.rawValue)")
                }
                XCTAssertEqual(got.map(\.weight), got.map(\.weight).sorted(by: >))
            }
            print("plates: \(exact) exact totals in \(unit.rawValue)")
            if unit == .lb { XCTAssertEqual(exact, 185, "every 2.5 lb from 45 to 505") } else { XCTAssertGreaterThan(exact, 200) }
        }
        // Whole kilos the search used to give up on.
        for total in [23.0, 24, 28, 63] { XCTAssertNil(BarbellLoad.problem(total, .kg)) }
        XCTAssertEqual(BarbellLoad.perSide(23, .kg)?.map(\.weight), [0.5, 0.5, 0.5])
        XCTAssertEqual(BarbellLoad.perSide(WeightUnit.lb.toKg(165), .lb)?.map(\.weight), [45, 10, 5])
        XCTAssertNil(BarbellLoad.perSide(19, .kg))
    }

    func testAMistypedWeightDrawsNoPlatesAndSaysSo() {
        for (unit, note) in [(WeightUnit.kg, "Over 1,000 kg. Check the weight."), (.lb, "Over 2,000 lb. Check the weight.")] {
            let most = BarbellLoad.most(unit)
            for total in [most + 0.5, 99_999, 9_999_999, 9_999_999_999] {
                XCTAssertNil(BarbellLoad.perSide(unit.toKg(total), unit), "\(total)")
                XCTAssertEqual(BarbellLoad.problem(total, unit), note, "\(total)")
            }
            XCTAssertNil(BarbellLoad.problem(most, unit))
            let plates = BarbellLoad.perSide(unit.toKg(most), unit) ?? []
            XCTAssertEqual(BarbellLoad.barWeight(unit) + 2 * plates.reduce(0) { $0 + $1.weight }, most, accuracy: 0.001)
        }
    }

    /// The slowest totals that still get plates: near the top, and only small plates can finish them.
    func testPlatesAreQuickForEveryKeyTyped() {
        let time = ContinuousClock().measure {
            for total in [998.0, 999, 999.5, 997] { _ = BarbellLoad.perSide(total, .kg) }
        }
        print("plates: 4 slowest totals in \(time)")
        XCTAssertLessThan(time, .milliseconds(100))
    }

    // MARK: VoiceOver

    func testTheSpokenClockChangesOnceAMinute() {
        XCTAssertEqual(Set((60..<120).map { Fmt.spoken(TimeInterval($0)) }).count, 1)
        XCTAssertNotEqual(Fmt.spoken(119), Fmt.spoken(120))
        XCTAssertNotEqual(Fmt.spoken(3600), Fmt.spoken(60))
    }

    func testTheEndOfARestIsSaidOnceAndASkipIsNot() async throws {
        store.rest.start(seconds: 1, anchor: UUID())
        store.rest.skip()
        store.rest.start(seconds: 1, anchor: UUID())
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertFalse(store.rest.isActive)
        XCTAssertEqual(said, ["Rest is over"])
    }

    func testUndoIsSaidOnce() async {
        let bar = Task { await UndoBar.timeUp("Set removed") }
        try? await Task.sleep(for: .milliseconds(300))
        bar.cancel()
        let up = await bar.value
        XCTAssertFalse(up)
        XCTAssertEqual(said, ["Set removed. Undo available."])
    }

    func testUndoLeavesAfterVoiceOverIsTurnedOff() async {
        var asked = 0
        let up = await UndoBar.timeUp("Set removed", second: .milliseconds(5)) { asked += 1; return asked <= 20 }
        XCTAssertTrue(up)
        XCTAssertEqual(asked, 25, "20 with VoiceOver, then the five seconds")
        XCTAssertEqual(said.count, 1)
    }
}
