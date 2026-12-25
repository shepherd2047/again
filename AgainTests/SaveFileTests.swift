import XCTest
@testable import Again

/// The save file (`again.json`) must keep reading what earlier builds wrote, and must survive
/// a round trip unchanged. See docs/data-rules.md.
final class SaveFileTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"),
                                "missing fixture \(name).json")
        return try Data(contentsOf: url)
    }

    private func decode(_ data: Data) throws -> Store.Snapshot {
        try JSONDecoder().decode(Store.Snapshot.self, from: data)
    }

    private func roundTrip(_ s: Store.Snapshot) throws -> Store.Snapshot {
        try decode(JSONEncoder().encode(s))
    }

    // MARK: Old files

    /// What main wrote in December 2026: every field present, dates as reference-date seconds.
    func testReadsMainFile() throws {
        let s = try decode(fixture("v0-main-2026-12"))
        XCTAssertEqual(s.finished.count, 1)
        let w = s.finished[0]
        XCTAssertEqual(w.name, "Leg day")
        XCTAssertEqual(w.start.timeIntervalSinceReferenceDate, 786_898_800)
        XCTAssertEqual(w.exercises.map(\.name), ["Squat", "Treadmill"])
        XCTAssertEqual(w.exercises[0].note, "Belt on the top set")
        XCTAssertEqual(w.exercises[0].sets[1].weightKg, 102.0582938)
        XCTAssertEqual(w.exercises[0].sets[1].rpe, 8.5)
        XCTAssertEqual(w.exercises[0].sets[0].loggedAt?.timeIntervalSinceReferenceDate, 786_899_100.5)
        XCTAssertNil(w.exercises[0].sets[1].loggedAt)
        XCTAssertEqual(w.exercises[1].sets[0].distanceM, 5234)
        XCTAssertEqual(s.active?.exercises[0].sets.map(\.done), [true, false])
        XCTAssertEqual(s.settings.unit, .lb)
        XCTAssertEqual(s.settings.weeklyGoal, 4)
        XCTAssertEqual(s.templates.first?.items.first?.exerciseName, "Squat")
        XCTAssertEqual(s.customExercises.first?.type, .weightReps)
    }

    /// Written by the CSV importer build (PR #1), which had `Workout.imported`.
    func testReadsImporterBuildFile() throws {
        let s = try decode(fixture("v0-pr1-imported"))
        XCTAssertEqual(s.finished.count, 2)
        XCTAssertEqual(s.finished[0].exercises[0].sets[0].weightKg, 61.234964)
        XCTAssertEqual(s.finished[1].sample, true)
    }

    /// Keys missing (older or hand-made files) or added by a newer build must not cost the history.
    func testMissingAndUnknownKeysDoNotFailTheFile() throws {
        let s = try decode(fixture("v0-sparse-keys"))
        XCTAssertEqual(s.finished.count, 2)
        let w = s.finished[0]
        XCTAssertEqual(w.name, "")
        XCTAssertNil(w.end)
        XCTAssertEqual(w.exercises.count, 2)
        XCTAssertEqual(w.exercises[0].note, "")
        XCTAssertEqual(w.exercises[0].sets.map(\.done), [true, false])
        XCTAssertEqual(w.exercises[0].sets.map(\.reps), [8, 7])
        XCTAssertEqual(w.exercises[1].sets, [])
        XCTAssertNotEqual(w.exercises[0].sets[0].id, w.exercises[0].sets[1].id)
        XCTAssertEqual(s.finished[1].name, "Futuristic")
        XCTAssertNil(s.active)
        // Settings this build cannot read fall back to defaults; the history above survives.
        XCTAssertEqual(s.settings.unit, .kg)
        XCTAssertEqual(s.settings.restSeconds, 90)
        XCTAssertEqual(s.settings.appearance, .system)
        XCTAssertFalse(s.settings.isWhole, "what stands in the file is kept")
        XCTAssertEqual(s.templates.map(\.name), ["No items", "Old"])
        XCTAssertEqual(s.templates[1].items.first?.sets, 3)
        XCTAssertEqual(s.customExercises, [])
    }

    /// A file that is not ours still fails as a whole, so Store sets it aside instead of guessing.
    /// One damaged workout does not (see DamagedWorkoutTests).
    func testBrokenStructureFails() {
        for text in [#"{"finished":{"name":"x"}}"#, #"{"finished":null}"#, #"{"finished":"x"}"#, "[]"] {
            XCTAssertThrowsError(try decode(Data(text.utf8)), text)
        }
    }

    // MARK: Round trips

    func testFixturesRoundTripUnchanged() throws {
        for name in ["v0-main-2026-12", "v0-pr1-imported", "v0-sparse-keys"] {
            let s = try decode(fixture(name))
            let again = try roundTrip(s)
            XCTAssertEqual(again.finished, s.finished, name)
            XCTAssertEqual(again.active, s.active, name)
            XCTAssertEqual(again.settings, s.settings, name)
            XCTAssertEqual(again.templates, s.templates, name)
            XCTAssertEqual(again.customExercises, s.customExercises, name)
        }
    }

    /// 2.5 years of synthetic history, larger than the owner's real one, survives encode and
    /// decode bit for bit (lb weights stored as kg included).
    func testLargeHistoryRoundTrip() throws {
        let history = SyntheticHistory.make()
        let sets = history.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } }
        XCTAssertGreaterThan(history.count, 673)
        XCTAssertGreaterThan(sets, 7_000)
        var settings = Settings()
        settings.unit = .lb
        let snap = Store.Snapshot(finished: history, active: history.last, settings: settings,
                                  templates: [Template(name: "Upper A", items: [TemplateItem(exerciseName: "Bench press")])],
                                  customExercises: [ExerciseInfo(name: "Glute kickback (machine)", logType: .weightReps)])
        let again = try roundTrip(snap)
        XCTAssertEqual(again.finished, history)
        XCTAssertEqual(again.active, history.last)
        XCTAssertEqual(again.settings, settings)
        XCTAssertEqual(again.templates, snap.templates)
        XCTAssertEqual(again.customExercises, snap.customExercises)
    }

    /// The encoder still writes every key the decoders above read, so older builds can read
    /// files this build writes.
    func testEncodedSetKeysMatchOldFormat() throws {
        let s = SetEntry(weightKg: 100, reps: 5, seconds: 30, distanceM: 1000, rpe: 8, done: true, loggedAt: .now)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        XCTAssertEqual(Set(obj.keys), ["id", "weightKg", "reps", "seconds", "distanceM", "rpe", "done", "loggedAt"])
        let e = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ExerciseEntry(name: "Squat"))) as? [String: Any])
        XCTAssertEqual(Set(e.keys), ["id", "name", "note", "sets"])
    }
}
