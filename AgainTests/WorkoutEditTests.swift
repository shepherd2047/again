import XCTest
@testable import Again

/// The draft of a finished workout: only what the owner changed is different (#50, design H09-H15).
@MainActor
final class WorkoutEditTests: XCTestCase {
    private func sample() -> Workout {
        var w = Workout(name: "Leg day", start: Date(timeIntervalSinceReferenceDate: 786_898_800))
        w.exercises = [
            ExerciseEntry(name: "Squat", sets: [
                SetEntry(weightKg: WeightUnit.lb.toKg(225), reps: 5, rpe: 8.5, done: true),
                SetEntry(weightKg: 102.0582938, reps: 5, done: true),
                SetEntry(weightKg: 60, reps: nil, done: true),  // imported with no reps
            ]),
            ExerciseEntry(name: "Treadmill", sets: [SetEntry(seconds: 1690, distanceM: 5234, done: true)]),
        ]
        return w
    }

    private func change(_ e: inout WorkoutEdit, _ ex: Int, _ set: Int, _ type: LogType, _ unit: WeightUnit,
                        _ typed: (inout SetDraft) -> Void) {
        let exercise = e.workout.exercises[ex], s = exercise.sets[set]
        var d = SetDraft(s, type: type, unit: unit)
        typed(&d)
        e.apply(d, to: s.id, in: exercise.id)
    }

    func testOpeningEverySetAndSavingKeepsEveryValueExactly() {
        for w in SyntheticHistory.make(years: 0.5) {
            for unit in WeightUnit.allCases {
                var e = WorkoutEdit(w)
                for (i, ex) in w.exercises.enumerated() {
                    for j in ex.sets.indices { change(&e, i, j, .weightReps, unit) { _ in } }
                }
                XCTAssertFalse(e.isChanged)
                XCTAssertEqual(e.result, w)
            }
        }
    }

    func testOnlyTheEditedFieldChanges() {
        let w = sample()
        var e = WorkoutEdit(w)
        change(&e, 0, 1, .weightReps, .kg) { $0.type("6", in: .reps) }
        change(&e, 1, 0, .distanceDuration, .lb) { $0.type("3000", in: .seconds) }
        var expected = w
        expected.exercises[0].sets[1].reps = 6         // the weight, shown as 102.06, is not rewritten
        expected.exercises[1].sets[0].seconds = 1800   // nor are the 5,234 m
        XCTAssertEqual(e.result, expected)
        XCTAssertEqual(e.original, w)
    }

    func testRenamingLeavesOldRecordsWithoutValuesAlone() {
        var e = WorkoutEdit(sample())
        e.workout.name = "  Legs "
        XCTAssertTrue(e.canSave)
        XCTAssertEqual(e.result.name, "Legs")
        XCTAssertEqual(e.result.exercises, e.original.exercises)
        XCTAssertNil(e.result.end)
        e.workout.name = "  \n"
        XCTAssertFalse(e.canSave)
    }

    func testANewSetStartsFromTheOneAboveWithoutItsEffort() {
        let w = sample()
        var e = WorkoutEdit(w)
        let new = e.newSet(in: w.exercises[1].id)
        XCTAssertEqual(new.distanceM, 5234)
        XCTAssertFalse(new.done)
        XCTAssertNil(new.rpe)
        var d = SetDraft(new, type: .distanceDuration, unit: .kg)
        d.type("2000", in: .seconds)
        e.add(d, as: new, in: w.exercises[1].id)
        let added = e.result.exercises[1].sets[1]
        XCTAssertEqual(added.distanceM, 5234)
        XCTAssertEqual(added.seconds, 1200)
        XCTAssertTrue(added.done)
        XCTAssertNil(added.loggedAt)
    }

    func testUndoPutsBackOnlyTheRemovedSet() throws {
        let w = sample()
        var e = WorkoutEdit(w)
        let squat = w.exercises[0]
        let r = try XCTUnwrap(e.remove(squat.sets[0].id, in: squat.id))
        XCTAssertEqual(r.message, "Set removed")
        change(&e, 0, 0, .weightReps, .kg) { $0.type("8", in: .reps) }
        e.restore(r)
        XCTAssertEqual(e.result.exercises[0].sets.map(\.id), squat.sets.map(\.id))
        XCTAssertEqual(e.result.exercises[0].sets[1].reps, 8, "a change made after the removal stays")
    }

    func testTheLastSetCannotBeSavedAway() throws {
        var w = sample()
        w.exercises = [ExerciseEntry(name: "Squat", sets: [SetEntry(weightKg: 60, reps: 5, done: true)])]
        var e = WorkoutEdit(w)
        let r = try XCTUnwrap(e.remove(w.exercises[0].sets[0].id, in: w.exercises[0].id))
        XCTAssertEqual(r.message, "Last set removed")
        XCTAssertFalse(e.canSave)
        e.add(exercises: ["Bench press"])
        XCTAssertFalse(e.canSave, "an exercise without sets is not a record")
        e.workout.exercises.removeAll()
        e.restore(r)
        XCTAssertTrue(e.canSave)
        XCTAssertFalse(e.isChanged)
    }

    // MARK: Date and time

    private let cal = Calendar.current
    private func at(_ day: Int, _ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    func testAWorkoutPastMidnightBelongsToTheDayItStarted() {
        let t = WorkoutTimes(start: at(15, 23, 45), end: at(16, 0, 20))
        XCTAssertNil(t.problem(now: at(16, 9, 0)))
        XCTAssertEqual(t.duration, 35 * 60)
        XCTAssertTrue(t.crossesDays(cal))
        let w = Workout(name: "Night", start: t.start, end: t.end)
        let days = HistoryDays.group([w], cal)
        XCTAssertEqual(days[cal.startOfDay(for: at(15, 12, 0))]?.map(\.id), [w.id])
        XCTAssertNil(days[cal.startOfDay(for: at(16, 12, 0))])
    }

    func testAnEarlierEndIsAnErrorNotTheNextDay() {
        XCTAssertEqual(WorkoutTimes(start: at(15, 7, 10), end: at(15, 6, 55)).problem(now: at(16, 9, 0)), "End must be after start.")
        XCTAssertNotNil(WorkoutTimes(start: at(15, 7, 10), end: at(15, 7, 10)).problem(now: at(16, 9, 0)))
        let open = WorkoutTimes(start: at(15, 7, 10), end: nil)
        XCTAssertNil(open.problem(now: at(16, 9, 0)))
        XCTAssertNil(open.duration, "a missing end is not 0 min")
    }

    func testAWorkoutCannotLieInTheFuture() {
        // Yesterday 18:00 moved to today, at 10:00: the times stay, and are refused.
        var t = WorkoutTimes(start: at(15, 18, 0), end: at(15, 19, 0))
        let now = at(16, 10, 0)
        XCTAssertNil(t.problem(now: now))
        t.move(to: now, cal)
        XCTAssertEqual(t, WorkoutTimes(start: at(16, 18, 0), end: at(16, 19, 0)))
        XCTAssertEqual(t.problem(now: now), "Start can’t be in the future.")
        XCTAssertEqual(WorkoutTimes(start: at(16, 9, 30), end: at(16, 10, 30)).problem(now: now), "End can’t be in the future.")
        XCTAssertNil(WorkoutTimes(start: at(16, 9, 30), end: now).problem(now: now))
        XCTAssertNotNil(WorkoutTimes(start: at(16, 10, 30), end: nil).problem(now: now))
    }

    func testTheCalendarFollowsATimeZoneChange() throws {
        let old = NSTimeZone.default
        defer { NSTimeZone.default = old }
        for id in ["Asia/Tokyo", "America/Los_Angeles"] {
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: id))
            try XCTSkipUnless(Calendar.current.timeZone.identifier == id, "the test can't change the time zone here")
            XCTAssertEqual(Calendar.sundayFirst.timeZone.identifier, id)
            XCTAssertEqual(Calendar.sundayFirst.firstWeekday, 1)
        }
    }

    func testTheChosenDayStaysTheSameDayInAnotherTimeZone() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")), la = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var a = Calendar(identifier: .gregorian), b = a
        a.timeZone = tokyo
        b.timeZone = la
        let first = DateComponents(year: 2026, month: 12, day: 1)
        XCTAssertEqual(a.date(from: first)!.sameDay(from: tokyo, to: la), b.date(from: first)!)
        XCTAssertEqual(b.date(from: first)!.sameDay(from: la, to: tokyo), a.date(from: first)!)
    }

    func testMovingTheDayKeepsBothTimes() {
        var t = WorkoutTimes(start: at(15, 23, 45), end: at(16, 0, 20))
        t.move(to: at(12, 9, 0), cal)
        XCTAssertEqual(t, WorkoutTimes(start: at(12, 23, 45), end: at(13, 0, 20)))
    }

    func testOnlyWholeRowsCountAsInSight() {
        // 20 rows of 52 pt scrolled so that row 9 is half under the heading.
        let rows = Dictionary(uniqueKeysWithValues: (0..<20).map { ($0, CGFloat($0) * 52 - 230 ... CGFloat($0) * 52 - 178) })
        XCTAssertEqual(VisibleSets.whole(rows, top: 200, bottom: 810), 10...20)
        XCTAssertNil(VisibleSets.whole([:], top: 200, bottom: 810))
    }
}
