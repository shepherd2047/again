import XCTest
@testable import Again

/// Editing one set: what can be typed, when Save is allowed, and what Save writes (rules 5 and 10).
@MainActor
final class SetDraftTests: XCTestCase {
    private func applied(_ d: SetDraft, to s: SetEntry) -> SetEntry { var s = s; d.apply(to: &s); return s }

    func testCorrectingRepsKeepsTheExactWeight() {
        // 61.23497 kg shows as 135 lb; saving other reps must not rewrite it from the rounded text.
        let s = SetEntry(weightKg: 61.234970, reps: 6, done: true)
        var d = SetDraft(s, type: .weightReps, unit: .lb)
        XCTAssertEqual(d.text(.weight), "135")
        d.type("5", in: .reps)
        let out = applied(d, to: s)
        XCTAssertEqual(out.reps, 5)
        XCTAssertEqual(out.weightKg, 61.234970)
        XCTAssertTrue(out.done)
    }

    func testZeroOrEmptyRepsCannotBeSaved() {
        var d = SetDraft(SetEntry(weightKg: 60, reps: 6), type: .weightReps, unit: .kg)
        XCTAssertNil(d.problem)
        d.type("0", in: .reps)
        XCTAssertEqual(d.problem?.field, .reps)
        d.type("", in: .reps)
        XCTAssertEqual(d.problem?.message, "Enter at least 1 rep.")
        d.type("5", in: .reps)
        XCTAssertNil(d.problem)
    }

    func testWeightTyping() {
        var d = SetDraft(SetEntry(reps: 5), type: .weightReps, unit: .kg)
        for (raw, kept) in [("62,5", "62.5"), ("62.505", "62.50"), ("1.2.3", "1.23"), (".5", "0.5"), ("abc", "")] {
            d.type(raw, in: .weight)
            XCTAssertEqual(d.text(.weight), kept)
        }
        d.type("62.5", in: .weight)
        XCTAssertEqual(applied(d, to: SetEntry(reps: 5)).weightKg, 62.5)
        d.type("", in: .weight)
        XCTAssertEqual(applied(d, to: SetEntry(weightKg: 60, reps: 5)).weightKg, 60, "never had a value here, so unchanged")
    }

    func testClearedWeightCannotBeSaved() {
        let shown = SetEntry(weightKg: 60, reps: 8)
        var d = SetDraft(shown, type: .weightReps, unit: .kg)
        d.type("", in: .weight)
        XCTAssertEqual(d.problem?.message, "Enter a weight to save.")
        d.type("0", in: .weight)
        XCTAssertNil(d.problem, "zero is a value the user may type")
    }

    func testOldRecordWithoutWeightCanStillBeCorrected() {
        let old = SetEntry(reps: 6, done: true)
        var d = SetDraft(old, type: .weightReps, unit: .kg)
        d.type("5", in: .reps)
        XCTAssertNil(d.problem)
        XCTAssertNil(applied(d, to: old).weightKg)
        XCTAssertNotNil(SetDraft(SetEntry(reps: 6), type: .weightReps, unit: .kg).problem, "a set to do needs one")
    }

    func testPlatesMustAddUp() {
        XCTAssertNil(BarbellLoad.problem(135, .lb))
        XCTAssertNil(BarbellLoad.problem(45, .lb))
        XCTAssertEqual(BarbellLoad.problem(136, .lb), "No exact plate match.")
        XCTAssertEqual(BarbellLoad.problem(35, .lb), "Below the 45 lb bar.")
    }

    func testNoEstimatedMaxAboveTenReps() {
        func session(_ reps: Int) -> ExerciseSession {
            ExerciseSession(workoutID: UUID(), date: .now, sets: [SetEntry(weightKg: 60, reps: reps, done: true)])
        }
        XCTAssertNil(session(15).bestE1RM)
        XCTAssertNotNil(session(5).bestE1RM)
    }

    func testTimeIsTypedLikeAMicrowave() {
        var d = SetDraft(SetEntry(seconds: 90), type: .duration, unit: .kg)
        XCTAssertEqual(d.text(.seconds), "01:30")
        d.type("01:305", in: .seconds)
        XCTAssertEqual(d.text(.seconds), "13:05")
        XCTAssertEqual(applied(d, to: SetEntry(seconds: 90)).seconds, 785)
        d.type("45", in: .seconds)
        XCTAssertEqual(applied(d, to: SetEntry()).seconds, 45)
        d.type("0", in: .seconds)
        XCTAssertEqual(d.problem?.field, .seconds)
    }

    func testImpossibleTimesCannotBeSaved() {
        var d = SetDraft(SetEntry(seconds: 600, distanceM: 5000), type: .distanceDuration, unit: .kg)
        for (typed, shown, problem) in [("2875", "28:75", "Seconds must be 00–59."), ("17209", "1:72:09", "Minutes must be 00–59."),
                                        ("", "", "Enter a time."), ("0", "", "Enter a time.")] {
            d.type(typed, in: .seconds)
            XCTAssertEqual(d.text(.seconds), shown)
            XCTAssertEqual(d.problem?.message, problem)
            XCTAssertEqual(d.problem?.field, .seconds)
        }
        for (typed, shown, seconds) in [("5", "00:05", 5), ("2820", "28:20", 1700), ("9000", "90:00", 5400), ("10209", "1:02:09", 3729)] {
            d.type(typed, in: .seconds)
            XCTAssertEqual(d.text(.seconds), shown)
            XCTAssertNil(d.problem)
            XCTAssertEqual(applied(d, to: SetEntry()).seconds, seconds)
        }
        // Deleting from the right empties the field; it never leaves a zero.
        d.type("00:0", in: .seconds)
        XCTAssertEqual(d.text(.seconds), "")
        XCTAssertEqual(SetDraft(SetEntry(seconds: 3729), type: .duration, unit: .kg).text(.seconds), "1:02:09")
    }

    func testTimeTypedOneKeyAtATime() {
        // The field shows the kept text, so each key arrives behind it.
        var d = SetDraft(SetEntry(seconds: 90), type: .duration, unit: .kg)
        d.type("", in: .seconds)
        for (key, shown) in [("2", "00:02"), ("8", "00:28"), ("7", "02:87"), ("5", "28:75")] {
            d.type(d.text(.seconds) + key, in: .seconds)
            XCTAssertEqual(d.text(.seconds), shown)
        }
        d.type(String(d.text(.seconds).dropLast()), in: .seconds)
        XCTAssertEqual(d.text(.seconds), "02:87")
    }

    func testEveryOpeningOfTheEditorIsNew() {
        // The same id would bring back the closing sheet with the other set's values in it.
        let ex = UUID(), set = UUID()
        XCTAssertNotEqual(SetEditTarget(exID: ex, setID: set, field: .reps).id, SetEditTarget(exID: ex, setID: set, field: .reps).id)
    }

    func testASecondTapOnTheSameSetKeepsItsEditor() {
        let ex = UUID(), set = UUID()
        let open = SetEditTarget(exID: ex, setID: set, field: .weight)
        XCTAssertEqual(SetEditTarget(exID: ex, setID: set, field: .reps).unless(open: open).id, open.id)
        // Another set, or the same one after closing, opens anew.
        let other = SetEditTarget(exID: ex, setID: UUID(), field: .reps)
        XCTAssertEqual(other.unless(open: open).id, other.id)
        XCTAssertEqual(other.unless(open: nil).id, other.id)
    }

    func testDistanceAndTimeAreBothNeeded() {
        var d = SetDraft(SetEntry(), type: .distanceDuration, unit: .kg)
        d.type("1200", in: .seconds)
        XCTAssertEqual(d.problem?.message, "Enter a distance.")
        d.type("42,1957", in: .distance)
        XCTAssertEqual(d.text(.distance), "42.195")
        XCTAssertNil(d.problem)
        // An old record without a distance can still have its time corrected, and gets no 0.
        let old = SetEntry(seconds: 600, done: true)
        var o = SetDraft(old, type: .distanceDuration, unit: .kg)
        o.type("1100", in: .seconds)
        XCTAssertNil(o.problem)
        XCTAssertNil(applied(o, to: old).distanceM)
    }

    func testSwitchingTheUnitNeverChangesTheStoredWeight() {
        let s = SetEntry(weightKg: 61.234970, reps: 5, done: true)
        var now = s
        for _ in 0..<20 {
            for unit in WeightUnit.allCases {
                let d = SetDraft(now, type: .weightReps, unit: unit)
                XCTAssertNil(d.problem)
                now = applied(d, to: now)
            }
        }
        XCTAssertEqual(now, s)
    }

    func testValuesAsShown() {
        XCTAssertEqual(Lift.text(SetEntry(weightKg: WeightUnit.lb.toKg(35), reps: 6), .assistedBodyweight, .lb), "35 lb assist × 6")
        XCTAssertEqual(Lift.text(SetEntry(weightKg: WeightUnit.lb.toKg(10), reps: 8), .weightedBodyweight, .lb), "+10 lb × 8")
        XCTAssertEqual(Lift.text(SetEntry(seconds: 1700), .distanceDuration, .kg), "— · 28:20")
        XCTAssertEqual(Lift.text(SetEntry(seconds: 90, distanceM: 1234), .distanceDuration, .kg), "1.234 km · 01:30")
        XCTAssertEqual(Lift.text(SetEntry(), .duration, .kg), "—")
        XCTAssertEqual(Fmt.amount(0.001), "<0.01")
        XCTAssertEqual(Fmt.amount(0), "0")
        XCTAssertEqual(Fmt.amount(120), "120")
        XCTAssertEqual(Fmt.amount(62.50), "62.5")
    }

    func testDistanceKeepsMetres() {
        var d = SetDraft(SetEntry(seconds: 600, distanceM: 1609.344), type: .distanceDuration, unit: .lb)
        XCTAssertEqual(d.text(.distance), "1")
        d.type("2", in: .distance)
        XCTAssertEqual(applied(d, to: SetEntry()).distanceM ?? 0, 3218.688, accuracy: 0.001)
    }
}
