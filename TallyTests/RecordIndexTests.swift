import XCTest
@testable import Tally

/// docs/data-rules.md, rule 6: one source of records.
final class RecordIndexTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func set(_ kg: Double?, _ reps: Int?, seconds: Int? = nil) -> SetEntry {
        SetEntry(weightKg: kg, reps: reps, seconds: seconds, done: true)
    }

    private func workout(_ n: Int, _ exercises: [(String, [SetEntry])], sample: Bool? = nil) -> Workout {
        Workout(name: "W\(n)", start: t0.addingTimeInterval(Double(n) * day),
                end: t0.addingTimeInterval(Double(n) * day + 3600),
                exercises: exercises.map { ExerciseEntry(name: $0.0, sets: $0.1) }, sample: sample)
    }

    private func build(_ ws: [Workout], custom: [ExerciseInfo] = []) -> RecordIndex {
        RecordIndex.build(ws, type: Store.logTypes(custom), key: Store.exerciseKeys(custom))
    }

    func testFirstSessionIsABaseline() {
        let w = workout(0, [("Squat", [set(100, 5)])])
        XCTAssertTrue(build([w]).events(w.id).isEmpty)
    }

    func testE1RMIgnoresSetsOverTenReps() {
        let a = workout(0, [("Squat", [set(100, 5)])])
        // 60 kg × 30 has a huge Epley estimate (120 kg) but over 10 reps doesn't count for e1RM.
        let b = workout(1, [("Squat", [set(60, 30)])])
        let index = build([a, b])
        XCTAssertNil(RecordIndex.e1RM(set(60, 30)))
        XCTAssertEqual(index.records(ExerciseKey.of("Squat"))?.e1RM?.set.reps, 5)
        // It is still a rep max for 6–20 reps (nothing logged there before).
        XCTAssertTrue(index.events(b.id).isEmpty, "no prior rep best for 30 reps, and 20+ isn't tracked")
    }

    func testRepMaxRecord() {
        let a = workout(0, [("Squat", [set(100, 5), set(80, 12)])])
        // 85 × 12 is outside the e1RM range, so it can only be a rep max: 85 kg beats 80 kg for 12.
        let b = workout(1, [("Squat", [set(85, 12)])])
        let events = build([a, b]).events(b.id)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.kind, .repMax(12))
        XCTAssertEqual(events.first?.previous.value ?? 0, 80, accuracy: 1e-9)
    }

    func testOneRecordPerExercisePerWorkoutE1RMFirst() {
        let a = workout(0, [("Squat", [set(100, 5), set(80, 8)])])
        let b = workout(1, [("Squat", [set(105, 5), set(85, 8)]), ("Squat", [set(110, 3)])])
        let events = build([a, b]).events(b.id)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.kind, .e1RM)
    }

    func testTiesAreNotRecords() {
        let a = workout(0, [("Squat", [set(100, 5)])])
        let b = workout(1, [("Squat", [set(100.004, 5)])])
        XCTAssertTrue(build([a, b]).events(b.id).isEmpty)
    }

    func testAssistedOneRepBetterIsARecord() {
        // Scores on assisted lifts move by tiny steps: a relative tolerance would hide them.
        let a = workout(0, [("Assisted pull-up", [set(20, 8)])])
        let b = workout(1, [("Assisted pull-up", [set(20, 9)])])
        let index = build([a, b])
        XCTAssertEqual(index.events(b.id).first?.kind, .best)
    }

    func testAliasesShareRecords() {
        let a = workout(0, [("Bench press", [set(80, 5)])])
        let b = workout(1, [("Barbell bench press", [set(85, 5)])])
        let index = build([a, b])
        XCTAssertEqual(ExerciseKey.of("Barbell bench press"), ExerciseKey.of(" bench PRESS "))
        XCTAssertEqual(index.events(b.id).first?.kind, .e1RM)
        XCTAssertEqual(index.records(ExerciseKey.of("Bench press"))?.sessions.count, 2)
    }

    func testCustomExerciseNamedLikeAnAliasStaysApart() {
        let custom = [ExerciseInfo(name: "Barbell bench press")]
        XCTAssertEqual(ExerciseKey.of("Barbell bench press", custom: Set(custom.map(\.id))), "barbell bench press")
        let a = workout(0, [("Bench press", [set(80, 5)])])
        let b = workout(1, [("Barbell bench press", [set(85, 5)])])
        XCTAssertTrue(build([a, b], custom: custom).events(b.id).isEmpty)
    }

    func testSamplesIgnoredWhenRealWorkoutsExist() {
        let s = workout(0, [("Squat", [set(200, 5)])], sample: true)
        let a = workout(1, [("Squat", [set(100, 5)])])
        let b = workout(2, [("Squat", [set(105, 5)])])
        let index = build([s, a, b])
        XCTAssertFalse(index.newestFirst.contains(s.id))
        XCTAssertEqual(index.events(b.id).first?.kind, .e1RM)
        // Samples alone still count, so a new user sees how records look.
        XCTAssertEqual(build([s]).newestFirst, [s.id])
    }

    /// The live tag and the finished record are the same function: for every workout W,
    /// evaluating W's sets against the index of what came before W gives exactly W's events.
    func testLiveEvaluationMatchesIndexOnSyntheticHistory() {
        let history = SyntheticHistory.make().sorted { $0.start < $1.start }
        let full = build(history)
        let types = Store.logTypes([]), keys = Store.exerciseKeys([])
        var checked = 0, records = 0
        // Every workout of the first 100 and the last 100, and every 5th in between.
        for (i, w) in history.enumerated() where i < 100 || i >= history.count - 100 || i % 5 == 0 {
            let prior = build(Array(history[..<i]))
            for (k, entry) in RecordIndex.sessions(of: w, key: keys) {
                let live = RecordIndex.evaluate(entry.sets, type: types(entry.name), prior: prior.records(k),
                                                workoutID: w.id, date: w.start)
                let stored = full.events(w.id).first { $0.key == k }
                XCTAssertEqual(live, stored, "\(w.start) \(entry.name)")
                checked += 1
                if stored != nil { records += 1 }
            }
        }
        XCTAssertGreaterThan(checked, 1_000)
        XCTAssertGreaterThan(records, 50)
    }

    func testBuildTimeOnTwoAndAHalfYears() {
        let history = SyntheticHistory.make()
        measure { _ = build(history) }
        let start = Date()
        _ = build(history)
        // Generous: the simulator under load is slow; on a phone this is a few ms.
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
