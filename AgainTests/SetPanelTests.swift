import XCTest
@testable import Again

/// The "Edit set" panel apart from its views: plates and bars, keys, steps, undo and what it writes.
@MainActor
final class SetPanelTests: XCTestCase {
    private typealias Key = SetPanelState.Key

    private func lb(_ v: Double) -> Double { WeightUnit.lb.toKg(v) }

    private func panel(_ set: SetEntry, _ type: LogType = .weightReps, _ unit: WeightUnit = .lb,
                       _ kind: PanelKind = .barbell, bar: Double? = nil, field: FieldKind = .weight) -> SetPanelState {
        var p = SetPanelState(draft: SetDraft(set, type: type, unit: unit), kind: kind, bar: bar)
        p.select(field == .weight ? type.fields[0] : field)
        return p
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
        XCTAssertEqual(p.plateProblem, .init(message: "Lighter than the 45 lb bar", near: [45], changeBar: true))
        XCTAssertNil(p.draft.problem, "can be saved")
        p.pick("30", in: .weight)
        XCTAssertEqual(applied(p, to: SetEntry()).weightKg, nil, "unchanged, so not written")
        p.pick("2500", in: .weight)
        XCTAssertEqual(p.plates, [])
        XCTAssertEqual(p.plateProblem, .init(message: "Over 2,000 lb. Check the weight."))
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
        XCTAssertEqual(p.hint, .text("35 + 2 × 10 per side"))
        XCTAssertEqual(p.caption(.weight), "55 per side")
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
        XCTAssertNil(p.plateProblem)
        XCTAssertEqual(p.caption(.weight), " ")
        XCTAssertEqual(p.plates, [45], "the last load that could be drawn")
        XCTAssertEqual(p.saveLabel, "Save 1 lb × 8", "Save keeps up")
        type("4", into: &p)
        type("7", into: &p)
        XCTAssertEqual(p.plates, [45])
        p.settle()
        XCTAssertEqual(p.plateProblem, .init(message: "Plates can’t make 147", near: [145, 147.5]))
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
        XCTAssertEqual(k.plateProblem, .init(message: "added, not loadable"))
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
        XCTAssertEqual(applied(SetPanelState(draft: d, kind: .barbell), to: SetEntry()).weightKg,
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

    // MARK: − and +

    func testBarbellMinusNeverGoesBelowTheBarOrRaises() {
        for (unit, step, bar, start) in [(WeightUnit.lb, 5.0, 45.0, 52.0), (.kg, 2.5, 20, 23)] {
            var p = panel(SetEntry(weightKg: unit.toKg(start), reps: 8), .weightReps, unit)
            XCTAssertTrue(p.canDecrease(.weight))
            p.step(.weight, by: -step)
            XCTAssertEqual(p.weight, max(bar, start - step))
            p.step(.weight, by: -step)
            p.step(.weight, by: -step)
            XCTAssertEqual(p.weight, bar)
            XCTAssertFalse(p.canDecrease(.weight))

            // Below the bar: − does nothing, + adds one step and no more.
            var low = panel(SetEntry(weightKg: unit.toKg(bar - 15), reps: 8, done: true), .weightReps, unit)
            XCTAssertFalse(low.canDecrease(.weight))
            low.step(.weight, by: -step)
            XCTAssertEqual(low.weight, bar - 15)
            XCTAssertFalse(low.canUndo)
            low.step(.weight, by: step)
            XCTAssertEqual(low.weight, bar - 15 + step)

            // From empty either button gives the bar.
            for d in [-step, step] {
                var empty = panel(SetEntry(reps: 8), .weightReps, unit)
                XCTAssertTrue(empty.canDecrease(.weight))
                empty.step(.weight, by: d)
                XCTAssertEqual(empty.weight, bar)
                XCTAssertEqual(empty.plates, [])
            }
        }
        var light = panel(SetEntry(weightKg: lb(35), reps: 8), bar: 35)
        XCTAssertFalse(light.canDecrease(.weight))
        light.step(.weight, by: 5)
        XCTAssertEqual(light.plates, [2.5])
    }

    func testEachKindsSteps() {
        let kinds: [(PanelKind, LogType, Double, Double)] = [
            (.barbell, .weightReps, 5, 2.5), (.number, .weightReps, 5, 2.5), (.dumbbell, .weightReps, 5, 2.5),
            (.kettlebell, .weightReps, 5, 4), (.machine, .weightReps, 5, 2.5), (.cable, .weightReps, 5, 2.5),
            (.assisted, .assistedBodyweight, 5, 2.5), (.weighted, .weightedBodyweight, 5, 2.5),
        ]
        for (kind, type, inLb, inKg) in kinds {
            for (unit, step) in [(WeightUnit.lb, inLb), (.kg, inKg)] {
                var p = panel(SetEntry(weightKg: unit.toKg(100), reps: 8), type, unit, kind)
                XCTAssertEqual(p.mainStep(.weight), step, "\(kind)")
                XCTAssertEqual(p.mainStep(.reps), 1)
                p.step(.weight, by: -step)
                p.step(.reps, by: 1)
                XCTAssertEqual(p.weight, 100 - step)
                XCTAssertEqual(p.text(.reps), "9")
                if kind != .barbell {
                    XCTAssertTrue(p.canDecrease(.weight))
                    p.step(.weight, by: -10_000)
                    XCTAssertEqual(p.weight, 0, "\(kind)")
                }
            }
        }
        var t = panel(SetEntry(seconds: 60), .duration, .lb, .duration)
        XCTAssertEqual(t.mainStep(.seconds), 15)
        t.step(.seconds, by: 15)
        XCTAssertEqual(t.text(.seconds), "01:15")
        var r = panel(SetEntry(reps: 3), .reps, .kg, .reps)
        r.openTyping(.reps)
        XCTAssertEqual(r.typingSteps.map(\.delta), [-5, 5])
        r.step(.reps, by: -5)
        XCTAssertEqual(r.text(.reps), "1")
        var d = panel(SetEntry(seconds: 600, distanceM: 2000), .distanceDuration, .kg, .distance)
        XCTAssertEqual(d.mainStep(.distance), 0.1)
        d.step(.distance, by: 0.1)
        XCTAssertEqual(d.text(.distance), "2.1")
        d.openTyping(.distance)
        XCTAssertEqual(d.typingSteps.map(\.delta), [-1, 1])
        d.openTyping(.seconds)
        XCTAssertEqual(d.typingSteps.map(\.delta), [-60, 60])
    }

    func testAHeldButtonIsOneUndoStep() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.step(.reps, by: 1)
        p.step(.weight, by: 5)
        for _ in 0..<6 { p.step(.weight, by: 5, repeating: true) }
        XCTAssertEqual(p.text(.weight), "170")
        p.undo()
        XCTAssertEqual(p.text(.weight), "135")
        p.undo()
        XCTAssertEqual(p.text(.reps), "8")
        XCTAssertFalse(p.canUndo)

        // Held down to the bar: it stops there, and one Undo takes all of it back.
        p.step(.weight, by: -5)
        for _ in 0..<30 { p.step(.weight, by: -5, repeating: true) }
        XCTAssertEqual(p.text(.weight), "45")
        p.undo()
        XCTAssertEqual(p.text(.weight), "135")
    }

    // MARK: Pages and typing

    func testItOpensOnTheFirstPageAndPagesKeepTheValues() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        XCTAssertEqual(p.page, .main)
        p.openPick()
        XCTAssertEqual(p.page, .pick)
        p.add(10)
        p.openTyping(.weight)
        XCTAssertEqual(p.page, .type)
        XCTAssertFalse(p.eachSide, "typing opens on Total")
        XCTAssertTrue(p.replacing)
        type("185", into: &p)
        XCTAssertFalse(p.replacing)
        p.done()
        XCTAssertEqual(p.page, .main)
        XCTAssertEqual(p.text(.weight), "185")
        XCTAssertEqual(p.plates, [45, 25], "Done settles the drawing")
        p.openTyping(.reps)
        type("5", into: &p)
        p.done()
        XCTAssertEqual(p.text(.reps), "5")
        XCTAssertEqual(p.text(.weight), "185")
    }

    func testTheFirstKeyReplaces() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.openTyping(.weight)
        type("9", into: &p)
        XCTAssertEqual(p.text(.weight), "9")
        type("5", into: &p)
        XCTAssertEqual(p.text(.weight), "95")
        p.done()
        p.openTyping(.weight)
        type("5", into: &p)
        XCTAssertEqual(p.text(.weight), "5")
    }

    func testEachSide() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.openTyping(.weight)
        p.setEachSide(true)
        XCTAssertEqual(p.sideText, "45")
        XCTAssertTrue(p.replacing)
        XCTAssertFalse(p.canUndo, "switching changes nothing")
        type("1", into: &p)
        XCTAssertEqual([p.sideText, p.text(.weight)], ["1", "47"])
        type("45", into: &p)
        XCTAssertEqual([p.sideText, p.text(.weight)], ["145", "335"])
        XCTAssertEqual(p.plates, [45, 45, 45, 10])
        XCTAssertEqual(p.saveLabel, "Save 335 lb × 8")
        type("<<<", into: &p)
        XCTAssertEqual([p.sideText, p.text(.weight)], ["", ""])
        XCTAssertEqual(p.plates, [])
        XCTAssertEqual(p.draft.problem?.message, "Enter a weight to save.")
        type("0", into: &p)
        XCTAssertEqual(p.text(.weight), "45", "nothing a side is the bar")
        type("<1.259.", into: &p)
        XCTAssertEqual([p.sideText, p.text(.weight)], ["1.25", "47.5"], "two places, one point")

        p.setEachSide(false)
        XCTAssertFalse(p.eachSide)
        XCTAssertTrue(p.replacing)
        type("95", into: &p)
        XCTAssertEqual(p.text(.weight), "95")
        p.setEachSide(true)
        XCTAssertEqual(p.sideText, "25")
        p.done()
        XCTAssertFalse(p.eachSide)
    }

    func testEachSideOpensEmptyWithoutASide() {
        for set in [SetEntry(reps: 8), SetEntry(weightKg: lb(30), reps: 8, done: true)] {
            var p = panel(set)
            p.openTyping(.weight)
            p.setEachSide(true)
            XCTAssertEqual(p.sideText, "")
            XCTAssertEqual(p.text(.weight), panel(set).text(.weight))
        }
        // Only the barbell has sides.
        var d = panel(SetEntry(weightKg: lb(25), reps: 8), .weightReps, .lb, .dumbbell)
        d.openTyping(.weight)
        d.setEachSide(true)
        XCTAssertFalse(d.eachSide)
    }

    func testEachSideKeysAreOneUndoStepAndRespectTheFieldsLength() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.openPick()
        p.add(10)
        p.openTyping(.weight)
        p.setEachSide(true)
        type("100", into: &p)
        XCTAssertEqual(p.text(.weight), "245")
        type("0000000", into: &p)
        XCTAssertEqual(p.weight, 45 + 2 * Double(p.sideText)!, "no cut-off total")
        p.done()
        p.undo()
        XCTAssertEqual(p.text(.weight), "155")
        p.undo()
        XCTAssertEqual(p.text(.weight), "135")
        XCTAssertFalse(p.canUndo)
    }

    func testUndoReachesAcrossPages() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        p.step(.reps, by: 1)
        p.openPick()
        p.add(10)
        p.openTyping(.weight)
        type("200", into: &p)
        p.done()
        p.openPick()
        for (weight, reps) in [("155", "9"), ("135", "9"), ("135", "8")] {
            XCTAssertTrue(p.undo())
            XCTAssertEqual([p.text(.weight), p.text(.reps)], [weight, reps])
        }
        XCTAssertFalse(p.canUndo)
    }

    // MARK: What the pages show

    func testFixButtonsForWhatPlatesCannotMake() {
        var p = panel(SetEntry(weightKg: lb(146), reps: 8, done: true))
        let odd = SetPanelState.PlateProblem(message: "Plates can’t make 146", near: [145, 147.5])
        XCTAssertEqual(p.plateProblem, odd)
        XCTAssertEqual(p.bottomRow(finished: false, lastSet: nil, lastTime: nil), .fix(odd))
        XCTAssertEqual(p.hint, .fix(odd))
        XCTAssertNil(p.draft.problem, "Save stays on")
        p.pick("145", in: .weight)
        XCTAssertNil(p.plateProblem)
        XCTAssertEqual(p.hint, .text("45 + 5 per side"))

        var light = panel(SetEntry(weightKg: lb(30), reps: 8, done: true))
        XCTAssertEqual(light.plateProblem, .init(message: "Lighter than the 45 lb bar", near: [45], changeBar: true))
        light.setBar(25)
        XCTAssertNil(light.plateProblem)
        // Nothing to offer: the row keeps its usual content.
        let heavy = panel(SetEntry(weightKg: lb(2500), reps: 8, done: true))
        XCTAssertEqual(heavy.bottomRow(finished: true, lastSet: nil, lastTime: nil), .note)
        let belt = panel(SetEntry(weightKg: lb(26), reps: 8, done: true), .weightedBodyweight, .lb, .weighted)
        XCTAssertEqual(belt.plateProblem?.hasButtons, false)
        XCTAssertEqual(belt.bottomRow(finished: false, lastSet: nil, lastTime: nil), .empty)
    }

    func testTheHintUnderThePlates() {
        var p = panel(SetEntry(reps: 8))
        XCTAssertEqual(p.hint, .text("Tap a plate to add one to each side"))
        p.add(45)
        XCTAssertEqual(p.hint, .text("Tap a plate to add one to each side"), "one plate is on the line above")
        p.add(10)
        XCTAssertEqual(p.hint, .text("45 + 10 per side"))
        var b = panel(SetEntry(reps: 8), .weightedBodyweight, .lb, .weighted)
        XCTAssertEqual(b.hint, .text("Tap a plate to hang it on the belt"))
        b.add(45)
        b.add(10)
        XCTAssertEqual(b.hint, .text("45 + 10 on the belt"))
    }

    func testTheLineUnderTheNumber() {
        func line(_ set: SetEntry, _ kind: PanelKind = .barbell, _ type: LogType = .weightReps, bar: Double? = nil) -> String {
            panel(set, type, .lb, kind, bar: bar).caption(.weight)
        }
        XCTAssertEqual(line(SetEntry(weightKg: lb(135))), "45 per side")
        XCTAssertEqual(line(SetEntry(weightKg: lb(45))), "empty bar")
        XCTAssertEqual(line(SetEntry()), "no weight yet")
        XCTAssertEqual(line(SetEntry(weightKg: lb(135)), bar: 35), "50 per side · 35 lb bar")
        XCTAssertEqual(line(SetEntry(weightKg: lb(35)), bar: 35), "empty 35 lb bar")
        XCTAssertEqual(line(SetEntry(), .weighted, .weightedBodyweight), "added weight")
        XCTAssertEqual(line(SetEntry(), .assisted, .assistedBodyweight), "assist")
        XCTAssertEqual(line(SetEntry(), .dumbbell), "each dumbbell")
        XCTAssertEqual(line(SetEntry(), .kettlebell), "kettlebell")
        XCTAssertEqual(line(SetEntry(), .number), "weight")
        XCTAssertEqual(panel(SetEntry()).caption(.reps), "reps")
    }

    func testSameAsAnEarlierSet() {
        var p = panel(SetEntry(weightKg: lb(135), reps: 8))
        let same = SetEntry(weightKg: lb(135), reps: 8, done: true), other = SetEntry(weightKg: lb(130), reps: 8, done: true)
        func row(_ set: SetEntry?, _ time: SetEntry?, finished: Bool = false) -> SetPanelState.BottomRow {
            p.bottomRow(finished: finished, lastSet: set, lastTime: time)
        }
        XCTAssertEqual(row(same, other), .same("last set"), "the set above comes first")
        XCTAssertEqual(row(other, same), .use("last set", other))
        XCTAssertEqual(row(nil, same), .same("last time"))
        XCTAssertEqual(row(nil, other), .use("last time", other))
        XCTAssertEqual(row(nil, nil), .empty)
        XCTAssertEqual(row(same, other, finished: true), .note)
        XCTAssertEqual(row(nil, SetEntry(reps: 8)), .same("last time"), "only what the earlier set has")
        p.fill(from: other)
        XCTAssertEqual(row(nil, other), .same("last time"))
    }

    func testEmptyBarAndNoWeightAreOfferedOnlyWhenTheyChangeSomething() {
        var p = panel(SetEntry(weightKg: lb(45), reps: 8))
        XCTAssertFalse(p.canEmpty)
        p.add(10)
        XCTAssertTrue(p.canEmpty)
        var b = panel(SetEntry(reps: 8), .weightedBodyweight, .lb, .weighted)
        XCTAssertTrue(b.canEmpty)
        b.empty()
        XCTAssertFalse(b.canEmpty)
        XCTAssertFalse(panel(SetEntry(), .weightReps, .lb, .dumbbell).canEmpty)
    }

    func testAFinishedSetOpenedAndLeftThroughEveryPageWritesNothing() {
        let s = SetEntry(weightKg: 61.234970, reps: 6, rpe: 9, done: true)
        var p = panel(s)
        p.openPick()
        p.done()
        p.openTyping(.weight)
        p.setEachSide(true)
        p.setEachSide(false)
        p.done()
        p.openTyping(.reps)
        p.done()
        XCTAssertEqual(applied(p, to: s), s)
        XCTAssertEqual(applied(p, to: s).weightKg?.bitPattern, s.weightKg?.bitPattern)
    }

    // MARK: Sizes

    func testTheReferenceScreensAreLaidOutAsDesigned() {
        // Sheet top on the screen, height inside the safe areas, and the spec's y values.
        let screens: [(width: CGFloat, top: CGFloat, height: CGFloat, indicator: Bool, y: [CGFloat])] = [
            // header, picture, its height, pill, weight, reps, row, Save, box, fix, grid, switch, keys
            (430, 69, 829, true, [84, 152, 240, 400, 492, 648, 770, 842, 400, 506, 560, 520, 584]),
            (402, 72, 768, true, [87, 155, 226, 389, 470, 612, 722, 788, 389, 491, 545, 497, 555]),
            (375, 30, 637, false, [34, 92, 150, 252, 349, 459, 545, 601, 248, 342, 396, 342, 399]),
        ]
        for s in screens {
            let f = PanelMetrics.fitting(height: s.height).frames(width: s.width, height: s.height, indicator: s.indicator)
            let got = [f.header.minY, f.picture.minY, f.picture.height - s.top, f.pill.minY, f.weight.minY, f.reps.minY,
                       f.row.minY, f.save.minY, f.box.minY, f.hint.minY, f.grid.minY, f.switcher.minY, f.keys.minY]
            XCTAssertEqual(got.map { $0 + s.top }, s.y, "\(s.width)")
        }
    }

    func testOtherScreensKeepTheirZonesApart() {
        for height in stride(from: CGFloat(540), through: 900, by: 7) {
            let m = PanelMetrics.fitting(height: height)
            for indicator in [true, false] {
                let f = m.frames(width: 375, height: height, indicator: indicator)
                XCTAssertLessThanOrEqual(f.header.maxY, f.picture.minY)
                XCTAssertLessThanOrEqual(f.picture.maxY, f.pill.minY, "\(height)")
                XCTAssertLessThanOrEqual(f.picture.height, 260)
                XCTAssertGreaterThanOrEqual(f.picture.height, 50, "\(height)")
                XCTAssertLessThanOrEqual(f.pill.midY + 24, f.weight.minY, "the pill's 48 to touch")
                XCTAssertLessThanOrEqual(f.weight.maxY + 8, f.reps.minY)
                XCTAssertLessThanOrEqual(f.reps.maxY + 8, f.row.minY)
                XCTAssertLessThanOrEqual(f.row.maxY + 8, f.save.minY)
                XCTAssertLessThanOrEqual(f.box.maxY, f.hint.minY)
                XCTAssertLessThanOrEqual(f.hint.maxY, f.grid.minY)
                XCTAssertLessThan(f.grid.maxY, f.row.minY)
                XCTAssertLessThan(f.box.maxY, f.switcher.minY)
                XCTAssertLessThan(f.switcher.maxY, f.keys.minY)
                XCTAssertLessThan(f.keys.maxY, f.save.minY)
                XCTAssertGreaterThanOrEqual(m.key, 47)
                XCTAssertGreaterThanOrEqual(min(f.row.height, f.save.height, f.weight.height, f.reps.height), 48)
            }
        }
    }
}
