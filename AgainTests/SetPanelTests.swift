import XCTest
@testable import Again

/// The "Edit set" panel apart from its views: plates and bars, keys, steps, undo and what it writes.
@MainActor
final class SetPanelTests: XCTestCase {
    private typealias Key = SetPanelState.Key

    private func lb(_ v: Double) -> Double { WeightUnit.lb.toKg(v) }

    private func panel(_ set: SetEntry, _ type: LogType = .weightReps, _ unit: WeightUnit = .lb,
                       _ kind: PanelKind = .barbell, bar: Double? = nil, field: FieldKind = .weight) -> SetPanelState {
        SetPanelState(draft: SetDraft(set, type: type, unit: unit), kind: kind, bar: bar, field: field)
    }

    private func type(_ keys: String, into p: inout SetPanelState) {
        for c in keys {
            p.press(c == "<" ? .delete : c == "." ? .point : .digit(c.wholeNumberValue!))
        }
    }

    private func applied(_ p: SetPanelState, to s: SetEntry) -> SetEntry { var s = s; p.draft.apply(to: &s); return s }

    private func side(_ total: Double, _ unit: WeightUnit = .lb, bar: Double? = nil) -> [Double]? {
        BarbellLoad.perSide(unit.toKg(total), unit, bar: bar)?.map(\.weight)
    }

    // 1
    func testPoundPlates() {
        XCTAssertEqual(side(135), [45])
        XCTAssertEqual(side(147.5), [45, 5, 1.25])
        XCTAssertEqual(side(45), [])
        XCTAssertEqual(side(495), [45, 45, 45, 45, 45])
        XCTAssertNotNil(BarbellLoad.problem(146, .lb))
        XCTAssertEqual(BarbellLoad.nearest(146, .lb, bar: 45), [145, 147.5])
    }

    // 2
    func testKiloPlates() {
        XCTAssertEqual(side(23, .kg), [0.5, 0.5, 0.5])
        XCTAssertNotNil(BarbellLoad.problem(21.5, .kg))
        XCTAssertEqual(BarbellLoad.nearest(21.5, .kg, bar: 20), [21, 22])
    }

    // 3
    func testBelowTheBarAndOverTheMost() {
        var p = panel(SetEntry(weightKg: lb(30), reps: 5, done: true))
        XCTAssertEqual(p.plates, [])
        XCTAssertEqual(p.info(note: false), .unloadable(message: "Lighter than the 45 lb bar", near: [45], changeBar: true))
        XCTAssertNil(p.draft.problem, "can be saved")
        p.pick("30", in: .weight)
        XCTAssertEqual(applied(p, to: SetEntry()).weightKg, nil, "unchanged, so not written")
        p.pick("2500", in: .weight)
        XCTAssertEqual(p.plates, [])
        XCTAssertEqual(p.info(note: false), .unloadable(message: "Over 2,000 lb. Check the weight.", near: [], changeBar: false))
    }

    // 4
    func testPairsBarAndUndo() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        XCTAssertEqual(p.add(45), "+45 each side · 225")
        XCTAssertEqual(p.text(.weight), "225")
        XCTAssertEqual(p.takeOff(), "−45 each side")
        XCTAssertEqual(p.text(.weight), "135")
        XCTAssertTrue(p.undo())
        XCTAssertEqual(p.text(.weight), "225")
        XCTAssertTrue(p.undo())
        p.setBar(35)
        XCTAssertEqual(p.text(.weight), "125")
        XCTAssertEqual(p.plates, [45])
        p.undo()
        XCTAssertEqual(p.bar, 45)
        XCTAssertEqual(p.text(.weight), "135")
        XCTAssertFalse(p.canUndo)
    }

    func testPlatesStayAsTappedAndTakeOffRemovesTheOutermost() {
        var p = panel(SetEntry(weightKg: lb(45), reps: 8))
        for plate in [10.0, 35, 10] { p.add(plate) }
        XCTAssertEqual(p.plates, [35, 10, 10])
        XCTAssertEqual(p.text(.weight), "155")
        XCTAssertEqual(p.label(.weight), "35 + 2 × 10 per side")
        p.takeOff(at: 0)
        XCTAssertEqual(p.plates, [10, 10])
        XCTAssertEqual(p.text(.weight), "85")
    }

    func testAChangedBarKeepsAWeightThePlatesDoNotMake() {
        var p = panel(SetEntry(weightKg: lb(30), reps: 5, done: true))
        p.setBar(25)
        XCTAssertEqual(p.text(.weight), "30")
        XCTAssertEqual(p.plates, [2.5])
    }

    func testATapAfterAnUnloadableWeightAddsToThePlatesDrawn() {
        var p = panel(SetEntry(weightKg: lb(146), reps: 5, done: true))
        XCTAssertEqual(p.plates, [45, 5])
        XCTAssertEqual(p.add(10), "From plates: +10 each side · 165")
    }

    func testTakeOffRightAfterTypingOnlyShowsTheTypedWeight() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        type("147", into: &p)
        XCTAssertEqual(p.plates, [45], "what is still on the bar")
        XCTAssertNil(p.takeOff(at: 0))
        XCTAssertTrue(p.settled)
        XCTAssertEqual(p.text(.weight), "147")
        XCTAssertEqual(p.plates, [45, 5])
        XCTAssertEqual(p.takeOff(), "−5 each side")
        XCTAssertEqual(p.text(.weight), "135")

        // Plates that already match what was typed come off at once.
        var q = panel(SetEntry(weightKg: lb(135), reps: 8))
        type("185", into: &q)
        XCTAssertEqual(q.takeOff(), "−25 each side")
        XCTAssertEqual(q.text(.weight), "135")
    }

    func testAStepDownLeavesAnEmptyFieldEmpty() {
        var p = panel(SetEntry(weightKg: lb(25), reps: 10, done: true), .weightReps, .lb, .dumbbell)
        type("<", into: &p)
        p.step(.weight, by: -5)
        XCTAssertEqual(p.text(.weight), "")
        XCTAssertEqual(p.draft.problem?.message, "Enter a weight to save.")
        p.step(.weight, by: 5)
        XCTAssertEqual(p.text(.weight), "5")
        p.select(.reps)
        type("<", into: &p)
        p.step(.reps, by: -1)
        XCTAssertEqual(p.text(.reps), "")
    }

    func testABarChangeOnADoneSetChangesOnlyTheWeightShown() {
        let set = SetEntry(weightKg: lb(135), reps: 8, rpe: 8, done: true)
        var p = panel(set)
        p.setBar(35)
        XCTAssertEqual(p.text(.weight), "125")
        var expected = set
        expected.weightKg = lb(125)
        XCTAssertEqual(applied(p, to: set), expected)

        // A weight the plates don't make stays as it is, so nothing is written.
        let odd = SetEntry(weightKg: lb(146), reps: 8, done: true)
        var q = panel(odd)
        q.setBar(35)
        XCTAssertEqual(applied(q, to: odd), odd)
    }

    func testSaveKeepsWhetherTheSetIsDone() {
        for done in [true, false] {
            let set = SetEntry(weightKg: lb(135), reps: 8, done: done)
            var p = panel(set)
            p.add(10)
            p.pick("6", in: .reps)
            let saved = applied(p, to: set)
            XCTAssertEqual(saved.done, done)
            XCTAssertEqual(saved.weightKg, lb(155))
            XCTAssertEqual(saved.reps, 6)
            XCTAssertEqual(saved.loggedAt, set.loggedAt)
        }
    }

    private func finishedBench() -> Workout {
        var w = Workout(name: "Push", start: Date(timeIntervalSinceReferenceDate: 786_898_800))
        w.exercises = [ExerciseEntry(name: "Bench press", sets: [SetEntry(weightKg: lb(135), reps: 8, done: true)])]
        return w
    }

    /// Cancel drops the panel without handing its draft over.
    func testCancelWritesNothing() {
        let w = finishedBench()
        let edit = WorkoutEdit(w)
        var p = panel(w.exercises[0].sets[0])
        p.add(45)
        p.pick("3", in: .reps)
        p.setBar(35)
        XCTAssertFalse(edit.isChanged)
        XCTAssertEqual(edit.result, w)
    }

    func testAddingASetFromThePanelInAFinishedWorkout() {
        let w = finishedBench()
        var edit = WorkoutEdit(w)
        let ex = w.exercises[0].id
        let new = edit.newSet(in: ex)
        var p = panel(new)
        XCTAssertNil(p.draft.problem, "starts from the set above")
        p.add(10)
        p.pick("5", in: .reps)
        edit.add(p.draft, as: new, in: ex)
        let sets = edit.result.exercises[0].sets
        XCTAssertEqual(sets.count, 2)
        XCTAssertEqual(sets[0], w.exercises[0].sets[0])
        XCTAssertEqual(sets[1].weightKg, lb(155))
        XCTAssertEqual(sets[1].reps, 5)
        XCTAssertTrue(sets[1].done)

        // Applying the panel again changes that set and adds none.
        var again = panel(sets[1])
        again.pick("4", in: .reps)
        edit.apply(again.draft, to: sets[1].id, in: ex)
        XCTAssertEqual(edit.result.exercises[0].sets.count, 2)
        XCTAssertEqual(edit.result.exercises[0].sets[1].reps, 4)
        XCTAssertEqual(edit.result.exercises[0].sets[1].weightKg, lb(155))
    }

    // 5
    func testKeys() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        type("185", into: &p)
        XCTAssertEqual(p.text(.weight), "185")
        p.undo()
        XCTAssertEqual(p.text(.weight), "135", "a run of typing is one step")
        type("<", into: &p)
        XCTAssertEqual(p.text(.weight), "", "delete as the first key clears")
        type(".5", into: &p)
        XCTAssertEqual(p.text(.weight), "0.5")
        p.select(.weight)
        type("1.259", into: &p)
        XCTAssertEqual(p.text(.weight), "1.25")
        p.select(.weight)
        type("12345678", into: &p)
        XCTAssertEqual(p.text(.weight), "1234567")
    }

    func testKeysReplaceAfterAnyOtherChange() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.add(10)
        type("9", into: &p)
        XCTAssertEqual(p.text(.weight), "9")
        p.select(.reps)
        type("12", into: &p)
        XCTAssertEqual(p.text(.reps), "12")
        XCTAssertEqual(p.text(.weight), "9")
    }

    func testUndoKeepsFiftySteps() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        for _ in 0..<60 { p.step(.reps, by: 1) }
        var n = 0
        while p.undo() { n += 1 }
        XCTAssertEqual(n, 50)
        XCTAssertEqual(p.text(.reps), "18")
    }

    /// Audit 1: nothing flashes while the number is half typed.
    func testErrorsAboutPlatesWaitForTheTypingToStop() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        type("1", into: &p)
        XCTAssertEqual(p.info(note: false), .chips)
        XCTAssertEqual(p.label(.weight), " ")
        XCTAssertEqual(p.plates, [45], "the last load that could be drawn")
        XCTAssertEqual(p.saveLabel, "Save 1 lb × 8", "Save keeps up")
        type("4", into: &p)
        type("7", into: &p)
        XCTAssertEqual(p.plates, [45])
        p.settle()
        XCTAssertEqual(p.label(.weight), "Not loadable")
        XCTAssertEqual(p.info(note: false), .unloadable(message: "Plates can’t make 147", near: [145, 147.5], changeBar: false))
        type(".5", into: &p)
        XCTAssertEqual(p.plates, [45, 5, 1.25], "what can be made shows at once")
    }

    // 6
    func testRepsAndTime() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8), field: .reps)
        type("1234", into: &p)
        XCTAssertEqual(p.text(.reps), "123")
        type(".", into: &p)
        XCTAssertEqual(p.text(.reps), "123")
        p.select(.reps)
        type("0", into: &p)
        XCTAssertEqual(p.draft.problem?.message, "Enter at least 1 rep.")
        XCTAssertEqual(p.saveLabel, "Save")

        var t = panel(SetEntry(seconds: 90), .duration, .lb, .duration, field: .seconds)
        type("175", into: &t)
        XCTAssertEqual(t.draft.problem?.message, "Seconds must be 00–59.")
        t.select(.seconds)
        type("2.", into: &t)
        XCTAssertEqual(t.text(.seconds), "02:00")
        type("<", into: &t)
        XCTAssertEqual(t.text(.seconds), "00:20")
        t.step(.seconds, by: -60)
        XCTAssertEqual(t.text(.seconds), "00:01", "never under a second")
    }

    func testStepsStayInRange() {
        var p = panel(SetEntry(weightKg: lb(5), reps: 1), .weightReps, .lb, .dumbbell)
        p.step(.weight, by: -5)
        p.step(.weight, by: -5)
        XCTAssertEqual(p.text(.weight), "0")
        p.step(.reps, by: -1)
        XCTAssertEqual(p.text(.reps), "1")
        p.step(.reps, by: 2000)
        XCTAssertEqual(p.text(.reps), "999")
    }

    // 7
    func testOpeningAndSavingChangesNothing() {
        let sets: [(SetEntry, LogType, WeightUnit, PanelKind)] = [
            (SetEntry(weightKg: 61.234970, reps: 6, done: true), .weightReps, .lb, .barbell),
            (SetEntry(weightKg: 61.23497012, reps: 6, done: true), .weightReps, .kg, .barbell),
            (SetEntry(weightKg: 22.6796185, reps: 10), .weightReps, .kg, .dumbbell),
            (SetEntry(weightKg: 10.123456, reps: 8, done: true), .weightedBodyweight, .kg, .weighted),
            (SetEntry(seconds: 1700, distanceM: 5000.123456), .distanceDuration, .lb, .distance),
            (SetEntry(seconds: 90), .duration, .kg, .duration),
            (SetEntry(reps: 12), .reps, .kg, .reps),
        ]
        for (s, type, unit, kind) in sets {
            let p = panel(s, type, unit, kind, field: type.fields[0])
            XCTAssertEqual(applied(p, to: s), s, "\(kind) \(unit)")
        }
    }

    func testReturningToTheOldValueWritesNothing() {
        let s = SetEntry(weightKg: 61.234970, reps: 6, done: true)
        var p = panel(s)
        p.add(45)
        p.takeOff()
        p.step(.reps, by: 1)
        p.step(.reps, by: -1)
        XCTAssertEqual(applied(p, to: s), s)
        XCTAssertEqual(applied(p, to: s).weightKg?.bitPattern, s.weightKg?.bitPattern)
    }

    func testAChipFillsWhatItHasAndLeavesTheRest() {
        let s = SetEntry(weightKg: 60, reps: 6, done: true)
        var p = panel(s, .weightReps, .kg)
        p.fill(from: SetEntry(reps: 9))
        XCTAssertEqual(p.text(.weight), "60")
        XCTAssertEqual(p.text(.reps), "9")
        XCTAssertEqual(applied(p, to: s).weightKg, 60)
        p.fill(from: SetEntry(weightKg: 100, reps: 3))
        XCTAssertEqual(p.plates, [25, 15])
        XCTAssertEqual(SetPanelState.chipText(SetEntry(seconds: 1690, distanceM: 5000), type: .distanceDuration, unit: .kg), "5 · 28:10")
    }

    // 8
    func testAnEmptyWeight() {
        XCTAssertEqual(panel(SetEntry(reps: 6)).draft.problem?.message, "Enter a weight to save.")
        let old = panel(SetEntry(reps: 6, done: true))
        XCTAssertNil(old.draft.problem)
        XCTAssertEqual(old.saveLabel, "Save 6 reps")
        var changed = panel(SetEntry(weightKg: 60, reps: 6, done: true))
        type("<", into: &changed)
        XCTAssertEqual(changed.draft.problem?.message, "Enter a weight to save.")
    }

    // 9, audit 3
    func testTheBelt() {
        var p = panel(SetEntry(reps: 8), .weightedBodyweight, .lb, .weighted)
        p.add(25)
        p.add(10)
        XCTAssertEqual(p.text(.weight), "35")
        XCTAssertEqual(p.drawn, [35])
        p.empty()
        XCTAssertEqual(p.text(.weight), "0")
        XCTAssertNil(p.draft.problem)
        XCTAssertEqual(applied(p, to: SetEntry()).weightKg, 0)

        var k = panel(SetEntry(weightKg: 22, reps: 8), .weightedBodyweight, .kg, .weighted)
        XCTAssertEqual(k.drawn, [20, 1.25, 0.5])
        XCTAssertEqual(k.label(.weight), "added, not loadable")
        k.add(5)
        XCTAssertEqual(k.text(.weight), "27")
        k.takeOff()
        XCTAssertLessThan(Double(k.text(.weight))!, 27)
        XCTAssertEqual(BarbellLoad.belt(200, .kg).count, 8, "as many as it takes")
    }

    // 10
    func testACommaLocale() {
        let german = Locale(identifier: "de_DE")
        XCTAssertEqual(localNumbers("147.5", german), "147,5")
        XCTAssertEqual(localNumbers("45 + 2.5 per side", german), "45 + 2,5 per side")
        XCTAssertEqual(localNumbers("Check the weight.", german), "Check the weight.")
        XCTAssertEqual(localNumbers("147.5", Locale(identifier: "en_US")), "147.5")
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        type("147.5", into: &p)
        XCTAssertEqual(p.text(.weight), "147.5")
        XCTAssertEqual(applied(p, to: SetEntry()).weightKg, lb(147.5))
        // And a comma that reaches the draft stores the same.
        var d = SetDraft(SetEntry(), type: .weightReps, unit: .lb)
        d.type("147,5", in: .weight)
        XCTAssertEqual(applied(SetPanelState(draft: d, kind: .barbell, field: .weight), to: SetEntry()).weightKg,
                       applied(p, to: SetEntry()).weightKg)
    }

    // 11, audit 4
    func testTheBarIsKeptPerExerciseAndUnit() throws {
        let suite = "bar-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(BarChoice.weight("bench press", .lb, in: defaults), 45)
        BarChoice.store(35, "bench press", .lb, in: defaults)
        XCTAssertEqual(BarChoice.weight("bench press", .lb, in: try XCTUnwrap(UserDefaults(suiteName: suite))), 35)
        XCTAssertEqual(BarChoice.weight("bench press", .kg, in: defaults), 20)
        XCTAssertEqual(BarChoice.weight("squat", .lb, in: defaults), 45)
        XCTAssertEqual(BarChoice.key("bench press", .lb), "barWeight.bench press.lb")
        XCTAssertEqual(side(125, bar: 35), [45])
        XCTAssertEqual(panel(SetEntry(weightKg: lb(125), reps: 5), bar: 35).plates, [45])
    }

    func testWhatEachKindShows() {
        var d = panel(SetEntry(weightKg: lb(25), reps: 10), .weightReps, .lb, .dumbbell)
        XCTAssertEqual(d.cells, ["10", "15", "20", "25", "30", "35", "40", "45"])
        XCTAssertEqual(d.stripReps, ["3", "5", "6", "8", "10", "12"])
        d.pick("10", in: .reps)
        XCTAssertEqual(d.cellField, .weight, "the cells stay weights")
        XCTAssertEqual(d.cells.first, "10", "and do not move")
        d.pick("40", in: .weight)
        XCTAssertEqual(d.selected, .weight)
        XCTAssertEqual(d.cells.first, "10")
        XCTAssertEqual(panel(SetEntry(weightKg: 16, reps: 15), .weightReps, .kg, .kettlebell).cells,
                       ["4", "8", "12", "16", "20", "24", "28", "32"])
        XCTAssertEqual(panel(SetEntry(reps: 15), .weightReps, .kg, .machine).stripReps?.last, "20")
        XCTAssertEqual(panel(SetEntry(), .weightReps, .kg, .cable).cells.first, "2.5")
        var run = panel(SetEntry(seconds: 1690, distanceM: 5000), .distanceDuration, .lb, .distance, field: .distance)
        XCTAssertEqual(run.cells.last, "13.1")
        XCTAssertNil(run.stripReps)
        run.select(.seconds)
        XCTAssertEqual(run.cells.first, "00:30")
        run.pick("10:00", in: .seconds)
        XCTAssertEqual(run.text(.seconds), "10:00")
        XCTAssertEqual(run.saveLabel, "Save 3.107 mi · 10:00")
        XCTAssertEqual(PanelKind(equipment: .ezBar, type: .weightReps), .number)
        XCTAssertEqual(PanelKind(equipment: .smithMachine, type: .weightReps), .number)
        XCTAssertEqual(PanelKind(equipment: nil, type: .weightReps), .number)
    }

    func testSizesFitTheirScreens() {
        // Inside the safe areas of the 430 × 932, 402 × 874 and 375 × 667 screens, and a short mid one.
        XCTAssertEqual(PanelMetrics.fitting(height: 829).caption, true)
        XCTAssertNotNil(PanelMetrics.fitting(height: 768).save)
        XCTAssertNil(PanelMetrics.fitting(height: 637).save)
        for height in [637.0, 700, 721, 738, 768, 829, 870] {
            let m = PanelMetrics.fitting(height: height)
            XCTAssertGreaterThanOrEqual(m.stage(height: height) - 24, 56, "\(height)")
            XCTAssertGreaterThanOrEqual(m.key, 48)
        }
    }
}
