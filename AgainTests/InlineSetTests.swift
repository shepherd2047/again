import XCTest
@testable import Again

/// The set opened in the list: changes apply at once, typing waits, one Log button.
@MainActor
final class InlineSetTests: XCTestCase {
    private var store: Store!
    private var saved: Workout?
    private var settings: Settings!
    private var session: LiveSetSession!
    private var defaults: UserDefaults!
    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private let suite = "InlineSetTests"

    override func setUp() async throws {
        store = Store()
        saved = store.active
        settings = store.settings
        store.settings.unit = .lb
        store.settings.restSeconds = 90
        store.rest.askedPermission = true
        store.rest.skip()
        store.selectedExerciseID = nil
        store.pickedSet = nil
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        store.rest.skip()
        store.active = saved
        store.settings = settings
        store.pickedSet = nil
        store.selectedExerciseID = nil
        store = nil
        session = nil
        defaults.removePersistentDomain(forName: suite)
    }

    private func lb(_ v: Double) -> Double { WeightUnit.lb.toKg(v) }
    private func name() -> String { "Inline test lift \(UUID().uuidString)" }

    /// Exercises with no history, so only their own sets fill anything in.
    private func start(_ exercises: [[SetEntry]], names: [String]? = nil) {
        var w = Workout(name: "Test", start: .now)
        w.exercises = exercises.enumerated().map { ExerciseEntry(name: names?[$0.offset] ?? name(), sets: $0.element) }
        store.active = w
        session = LiveSetSession(store: store, defaults: defaults, now: { [unowned self] in clock })
        session.sync()
    }

    private func ref(_ e: Int, _ s: Int) -> SetRef {
        SetRef(exID: store.active!.exercises[e].id, setID: store.active!.exercises[e].sets[s].id)
    }
    private func entry(_ e: Int, _ s: Int) -> SetEntry { store.active!.exercises[e].sets[s] }
    private func set(_ w: Double, _ r: Int, done: Bool = false) -> SetEntry { SetEntry(weightKg: lb(w), reps: r, done: done) }
    private func step(_ k: FieldKind, _ d: Double) { session.act { $0.step(k, by: d) } }
    private func type(_ text: String, in k: FieldKind) {
        session.act { $0.openTyping(k) }
        for c in text { session.press(c == "." ? .point : .digit(c.wholeNumberValue!)) }
    }
    private func done() { session.act { $0.done() } }
    private func erase(_ count: Int) { for _ in 0..<count { session.press(.delete) } }
    private var text: String { session.opened!.panel.text(.weight) }

    // MARK: 1. At once

    func testStepsApplyAtOnceAndCompareWithTheLastApplied() {
        start([[set(155, 5)]])
        step(.weight, 5)
        XCTAssertEqual(entry(0, 0).weightKg, lb(160))
        step(.weight, -5)
        XCTAssertEqual(entry(0, 0).weightKg, lb(155))
        XCTAssertEqual(entry(0, 0).reps, 5)
        XCTAssertFalse(entry(0, 0).done)
    }

    func testOnlyChangedFieldsAreWrittenOverSuggestions() {
        start([[set(155, 5, done: true), SetEntry()]])
        XCTAssertEqual(session.opened?.ref, ref(0, 1))
        XCTAssertEqual(text, "155")
        step(.reps, 1)
        XCTAssertNil(entry(0, 1).weightKg)
        XCTAssertEqual(entry(0, 1).reps, 6)
    }

    func testAnUntouchedSetStaysAsStored() {
        start([[set(155, 5, done: true), SetEntry(reps: 3), SetEntry()]])
        let before = entry(0, 1)
        session.act { $0.openPick() }
        done()
        session.act { $0.openTyping(.weight) }
        done()
        session.open(ref(0, 2))
        session.background()
        XCTAssertEqual(entry(0, 1), before)
        XCTAssertEqual(entry(0, 2), SetEntry(id: entry(0, 2).id))
    }

    func testPlatesBarAndPicksApply() {
        let barbell = "Squat"
        start([[set(135, 5)]], names: [barbell])
        XCTAssertEqual(session.opened?.panel.kind, .barbell)
        session.act { $0.add(10) }
        XCTAssertEqual(entry(0, 0).weightKg, lb(155))
        session.act { $0.takeOff() }
        XCTAssertEqual(entry(0, 0).weightKg, lb(135))
        session.act { $0.pick("8", in: .reps) }
        XCTAssertEqual(entry(0, 0).reps, 8)
        session.act { $0.setBar(35) }
        XCTAssertEqual(entry(0, 0).weightKg, lb(125))
        XCTAssertEqual(BarChoice.weight(store.exerciseKey(barbell), .lb, in: defaults), 35)
        session.act { $0.empty() }
        XCTAssertEqual(entry(0, 0).weightKg, lb(35))
        session.act { $0.fill(from: SetEntry(weightKg: self.lb(225), reps: 3)) }
        XCTAssertEqual(entry(0, 0).weightKg, lb(225))
        XCTAssertEqual(entry(0, 0).reps, 3)
    }

    // MARK: 2. Undo

    func testUndoStepByStepRestoresTheExactSet() {
        start([[set(155, 5, done: true), SetEntry()]])
        let before = entry(0, 1)
        step(.weight, 5)
        step(.reps, 1)
        session.undo()
        XCTAssertEqual(entry(0, 1).weightKg, lb(160))
        XCTAssertNil(entry(0, 1).reps)
        session.undo()
        XCTAssertEqual(entry(0, 1), before)
        XCTAssertEqual(text, "155")
        XCTAssertEqual(session.opened?.canUndo, false)
    }

    func testAHeldButtonIsOneStep() {
        let odd = SetEntry(weightKg: 70.123456, reps: 5)
        start([[odd]])
        step(.weight, 5)
        session.act(repeating: true) { $0.step(.weight, by: 5, repeating: true) }
        session.undo()
        XCTAssertEqual(entry(0, 0), odd)
    }

    func testUndoAfterTypingRestoresTheValueAndPlates() {
        start([[set(135, 5)]], names: ["Squat"])
        let before = entry(0, 0)
        type("225", in: .weight)
        done()
        session.undo()
        XCTAssertEqual(entry(0, 0), before)
        XCTAssertEqual(session.opened?.panel.plates, [45])
    }

    // MARK: 3. Typing

    func testTypingWaitsForDone() {
        start([[set(155, 5)]])
        let before = entry(0, 0)
        type("2", in: .weight)
        session.press(.digit(2))
        XCTAssertEqual(entry(0, 0), before)
        session.press(.digit(5))
        done()
        XCTAssertEqual(entry(0, 0).weightKg, lb(225))
    }

    func testEachSideAndATrailingPoint() {
        start([[set(135, 5)]], names: ["Squat"])
        session.act { $0.openTyping(.weight) }
        session.act { $0.setEachSide(true) }
        for d in [5, 0] { session.press(.digit(d)) }
        XCTAssertEqual(entry(0, 0).weightKg, lb(135))
        done()
        XCTAssertEqual(entry(0, 0).weightKg, lb(145))
        type("155.", in: .weight)
        done()
        XCTAssertEqual(text, "155")
    }

    func testMovingFieldsOrToAnotherSetCommits() {
        start([[set(155, 5), set(155, 5)]])
        type("160", in: .weight)
        session.act { $0.openTyping(.reps) }
        XCTAssertEqual(entry(0, 0).weightKg, lb(160))
        session.press(.digit(8))
        session.open(ref(0, 1))
        XCTAssertEqual(entry(0, 0).reps, 8)
        type("170", in: .weight)
        done()
        XCTAssertEqual(entry(0, 1).weightKg, lb(170))
    }

    func testInvalidTextGoesBackToTheLastApplied() {
        start([[set(155, 5), set(155, 5)]])
        step(.weight, 5)
        type("1", in: .weight)
        erase(1)
        done()
        XCTAssertEqual(entry(0, 0).weightKg, lb(160))
        XCTAssertEqual(text, "160")
        type("0", in: .reps)
        session.open(ref(0, 1))
        XCTAssertEqual(entry(0, 0).reps, 5)
    }

    // MARK: 4. Log

    func testLoggingAnUntouchedSetStoresWhatTheCircleStored() {
        start([[set(155, 5, done: true), SetEntry(), SetEntry()]])
        XCTAssertEqual(session.logLabel, "Log 155 lb × 5")
        XCTAssertEqual(session.log(), .logged)
        let s = entry(0, 1)
        XCTAssertTrue(s.done)
        XCTAssertEqual(s.weightKg, lb(155))
        XCTAssertEqual(s.reps, 5)
        XCTAssertNotNil(s.loggedAt)
        XCTAssertEqual(store.rest.saved, store.rest.saved(for: s.id))
        XCTAssertNotNil(store.rest.saved(for: s.id))
        XCTAssertEqual(session.opened?.ref, ref(0, 2))
        XCTAssertEqual(session.lastLogged, ref(0, 1))
    }

    func testLoggingTakesTheShownValuesAndTypedOnes() {
        start([[set(155, 5, done: true), SetEntry()]])
        step(.weight, 5)
        type("8", in: .reps)
        XCTAssertEqual(session.log(), .logged)
        XCTAssertEqual(entry(0, 1).weightKg, lb(160))
        XCTAssertEqual(entry(0, 1).reps, 8)
        XCTAssertNil(session.opened)
    }

    func testASecondTapWithin700MillisecondsIsIgnored() {
        start([[set(155, 5), set(155, 5), set(155, 5)]])
        XCTAssertEqual(session.log(), .logged)
        clock += 0.69
        XCTAssertEqual(session.log(), .ignored)
        XCTAssertFalse(entry(0, 1).done)
        clock += 0.02
        XCTAssertEqual(session.log(), .logged)
    }

    func testTheGuardAlsoFollowsBackToTheCurrentSet() {
        start([[set(155, 5, done: true), set(155, 5)]])
        session.open(ref(0, 0))
        XCTAssertEqual(session.log(), .ignored)
        session.backToCurrent()
        XCTAssertEqual(session.opened?.ref, ref(0, 1))
        XCTAssertEqual(session.log(), .ignored)
        clock += 0.71
        XCTAssertEqual(session.log(), .logged)
    }

    func testAMissingValueOpensItsKeys() {
        start([[SetEntry(weightKg: 60)]])
        XCTAssertEqual(session.missing, .reps)
        XCTAssertEqual(session.log(), .missing(.reps))
        XCTAssertFalse(entry(0, 0).done)
        XCTAssertEqual(session.opened?.panel.page, .type)
        XCTAssertEqual(session.opened?.panel.selected, .reps)
        session.press(.digit(5))
        XCTAssertNil(session.missing)
        XCTAssertEqual(session.log(), .logged)
        XCTAssertEqual(entry(0, 0).reps, 5)
    }

    func testTheCircleOnAnotherRowLogsIt() {
        start([[set(155, 5), set(150, 5)]])
        XCTAssertEqual(session.logRow(ref(0, 1)), .logged)
        XCTAssertTrue(entry(0, 1).done)
        XCTAssertFalse(entry(0, 0).done)
        XCTAssertEqual(session.opened?.ref, ref(0, 0))
    }

    // MARK: Undo of a logging

    func testUndoLogBringsBackTheStoredSetAndTheRestItReplaced() {
        start([[set(155, 5, done: true), SetEntry(), SetEntry()]])
        XCTAssertFalse(session.canUndoLog)
        let first = entry(0, 1), second = entry(0, 2)
        session.log()
        let rest = store.rest.saved
        clock += 1
        session.log()
        XCTAssertTrue(session.canUndoLog)
        session.undoLog()
        XCTAssertEqual(entry(0, 2), second)
        XCTAssertNotEqual(entry(0, 1), first)
        XCTAssertEqual(store.rest.saved, rest)
        XCTAssertEqual(session.opened?.ref, ref(0, 2))
        // Only the last one.
        XCTAssertFalse(session.canUndoLog)
    }

    func testUndoLogFromTheCircle() {
        start([[set(155, 5), set(150, 5)]])
        let before = entry(0, 1)
        session.logRow(ref(0, 1))
        session.open(ref(0, 1))
        session.undoLog()
        XCTAssertEqual(entry(0, 1), before)
        XCTAssertNil(store.rest.saved)
        XCTAssertEqual(session.opened?.ref, ref(0, 1))
        XCTAssertFalse(session.isCorrecting)
    }

    func testNoUndoOfALogCorrectedSince() {
        start([[set(155, 5), set(150, 5)]])
        session.logRow(ref(0, 1))
        session.open(ref(0, 1))
        step(.reps, 1)
        XCTAssertFalse(session.canUndoLog)
        session.undoLog()
        XCTAssertTrue(entry(0, 1).done)
        XCTAssertEqual(entry(0, 1).reps, 6)
    }

    func testNoUndoOfALogOnceAnRPEIsGiven() {
        start([[set(155, 5), set(155, 5)]])
        session.log()
        store.updateSet(ref(0, 0).exID, ref(0, 0).setID) { $0.rpe = 8 }
        XCTAssertFalse(session.canUndoLog)
        session.undoLog()
        XCTAssertTrue(entry(0, 0).done)
        XCTAssertEqual(entry(0, 0).rpe, 8)
    }

    func testNoUndoOfACorrectionOnceAnRPEIsGiven() {
        start([[set(155, 5, done: true), set(155, 5)]])
        session.open(ref(0, 0))
        step(.weight, 5)
        session.backToCurrent()
        store.updateSet(ref(0, 0).exID, ref(0, 0).setID) { $0.rpe = 8 }
        let now = entry(0, 0)
        XCTAssertFalse(session.canUndoCorrection)
        session.undoCorrection()
        XCTAssertEqual(entry(0, 0), now)
    }

    func testUndoCorrectionRefusesASetChangedSince() {
        start([[set(155, 5, done: true), set(155, 5)]])
        for change in [{ (s: inout SetEntry) in s.reps = 9 }, { (s: inout SetEntry) in s.done = false }] {
            session.open(ref(0, 0))
            step(.weight, 5)
            session.backToCurrent()
            store.updateSet(ref(0, 0).exID, ref(0, 0).setID, change)
            let now = entry(0, 0)
            XCTAssertFalse(session.canUndoCorrection)
            session.undoCorrection()
            XCTAssertEqual(entry(0, 0), now)
            store.updateSet(ref(0, 0).exID, ref(0, 0).setID) { $0.done = true }
            session.sync()
        }
    }

    // MARK: Rounding, background, settling

    func testBackAtTheOpeningTextStoresTheOriginalNumber() {
        store.settings.unit = .kg
        start([[set(155, 5)]])
        let pounds = entry(0, 0)
        step(.weight, 2.5)
        step(.weight, -2.5)
        XCTAssertEqual(entry(0, 0).weightKg, pounds.weightKg)

        store.settings.unit = .lb
        start([[SetEntry(weightKg: 70, reps: 5)]])
        step(.weight, 5)
        step(.weight, -5)
        XCTAssertEqual(entry(0, 0).weightKg, 70)
        step(.reps, 1)
        XCTAssertEqual(entry(0, 0).weightKg, 70)
    }

    func testBackgroundKeepsTypedTextInMemoryOnly() {
        start([[set(155, 5, done: true), set(155, 5)]])
        for i in [1, 0] {
            session.open(ref(0, i))
            let before = entry(0, i)
            type("225", in: .weight)
            session.background()
            session.sync()
            XCTAssertEqual(entry(0, i), before)
            XCTAssertEqual(text, "225")
        }
    }

    func testSettlingAppliesValidTypingAndBlocksOnInvalid() {
        start([[set(155, 5)]])
        type("0", in: .reps)
        XCTAssertEqual(session.settleTyping(), "Enter at least 1 rep.")
        XCTAssertEqual(entry(0, 0).reps, 5)
        XCTAssertEqual(session.opened?.panel.text(.reps), "0")
        session.press(.delete)
        session.press(.digit(8))
        XCTAssertNil(session.settleTyping())
        XCTAssertEqual(entry(0, 0).reps, 8)

        var (edit, inline, spec) = history([set(155, 5, done: true)])
        let ex = edit.workout.exercises[0]
        inline.open(SetRef(exID: ex.id, setID: ex.sets[0].id), spec: spec, in: &edit)
        inline.act(in: &edit) { $0.openTyping(.reps) }
        inline.press(.digit(0))
        XCTAssertNotNil(inline.settleTyping(in: &edit))
        inline.press(.delete)
        inline.press(.digit(3))
        XCTAssertNil(inline.settleTyping(in: &edit))
        XCTAssertEqual(edit.result.exercises[0].sets[0].reps, 3)
    }

    func testUndoLogLeavesALaterRestAlone() {
        start([[set(155, 5), set(155, 5), set(155, 5)]])
        session.log()
        clock += 1
        session.log()
        store.rest.skip()
        session.undoLog()
        XCTAssertNil(store.rest.saved)

        session.log()
        store.rest.start(seconds: 30, anchor: ref(0, 0).setID)
        let mine = store.rest.saved
        session.undoLog()
        XCTAssertEqual(store.rest.saved, mine)
        XCTAssertFalse(entry(0, 1).done)
    }

    func testNoUndoOfALogTakenBackElsewhere() {
        start([[set(155, 5), set(155, 5)]])
        session.log()
        store.markIncomplete(ref(0, 0).exID, ref(0, 0).setID)
        XCTAssertFalse(session.canUndoLog)
    }

    // MARK: The label says what is logged

    func testEmptiedTypingIsNeverLoggedAsTheOldValue() {
        start([[set(155, 5), set(155, 5)]])
        type("1", in: .reps)
        erase(1)
        XCTAssertEqual(session.logLabel, "Log")
        XCTAssertEqual(session.logProblem, "Enter at least 1 rep.")
        XCTAssertEqual(session.log(), .invalid(.reps, "Enter at least 1 rep."))
        XCTAssertEqual(session.logRow(ref(0, 0)), .invalid(.reps, "Enter at least 1 rep."))
        XCTAssertFalse(entry(0, 0).done)
        XCTAssertEqual(session.opened?.panel.page, .type)
        session.press(.digit(3))
        XCTAssertEqual(session.logLabel, "Log 155 lb × 3")
        XCTAssertEqual(session.log(), .logged)
        XCTAssertEqual(entry(0, 0).reps, 3)
    }

    func testInvalidTimeIsNotLogged() throws {
        start([[SetEntry(seconds: 60)]], names: [try exercise(.duration)])
        type("75", in: .seconds)
        XCTAssertEqual(session.log(), .invalid(.seconds, "Seconds must be 00–59."))
        XCTAssertFalse(entry(0, 0).done)
    }

    func testWithNothingToFallBackOnLogIsOffWithTheReason() {
        start([[SetEntry(weightKg: lb(100))]])
        XCTAssertEqual(session.logLabel, "Log 100 lb")
        XCTAssertEqual(session.logProblem, "Enter at least 1 rep.")
        XCTAssertEqual(session.log(), .missing(.reps))
        XCTAssertFalse(entry(0, 0).done)
    }

    // MARK: 5. Correcting

    func testCorrectingNeverLogsAgainNorTouchesTheRest() {
        start([[set(155, 5), set(155, 5), set(155, 5)]])
        session.log()
        let rest = store.rest.saved
        let at = entry(0, 0).loggedAt
        session.open(ref(0, 0))
        XCTAssertTrue(session.isCorrecting)
        XCTAssertEqual(session.home, ref(0, 1))
        step(.reps, 1)
        XCTAssertEqual(entry(0, 0).reps, 6)
        XCTAssertTrue(entry(0, 0).done)
        XCTAssertEqual(entry(0, 0).loggedAt, at)
        XCTAssertEqual(store.rest.saved, rest)
        XCTAssertEqual(session.logRow(ref(0, 0)), .ignored)
    }

    func testCorrectionUndoSurvivesMovingOnUntilTheNextLog() {
        start([[set(155, 5, done: true), set(155, 5), set(155, 5)]])
        let before = entry(0, 0)
        session.open(ref(0, 0))
        step(.weight, 5)
        session.backToCurrent()
        step(.weight, 5)
        XCTAssertTrue(session.canUndoCorrection)
        session.undoCorrection()
        XCTAssertEqual(entry(0, 0), before)
        XCTAssertEqual(entry(0, 1).weightKg, lb(160))
        XCTAssertFalse(session.canUndoCorrection)

        session.open(ref(0, 0))
        step(.weight, 5)
        session.backToCurrent()
        clock += 1
        session.log()
        XCTAssertFalse(session.canUndoCorrection)
        XCTAssertEqual(entry(0, 0).weightKg, lb(160))
    }

    func testReopeningKeepsTheUndoAndTheNextCorrectionReplacesIt() {
        start([[set(155, 5, done: true), set(155, 5, done: true), set(155, 5)]])
        let first = entry(0, 0), second = entry(0, 1)
        session.open(ref(0, 0))
        step(.reps, 1)
        session.open(ref(0, 2))
        session.open(ref(0, 0))
        session.undo()
        XCTAssertEqual(entry(0, 0), first)
        step(.reps, 1)
        session.open(ref(0, 1))
        XCTAssertTrue(session.canUndoCorrection)
        step(.reps, 1)
        XCTAssertFalse(session.canUndoCorrection)
        session.undo()
        XCTAssertEqual(entry(0, 1), second)
    }

    // MARK: 6. A finished workout

    private func history(_ sets: [SetEntry], type: LogType = .weightReps) -> (WorkoutEdit, InlineSets, SetSpec) {
        let w = Workout(name: "Old", start: .now.addingTimeInterval(-3600), end: .now,
                        exercises: [ExerciseEntry(name: "Old lift", sets: sets)])
        var inline = InlineSets()
        inline.defaults = defaults
        return (WorkoutEdit(w), inline, SetSpec(type: type, unit: .lb, kind: PanelKind(equipment: nil, type: type), exerciseKey: "old"))
    }

    func testHistoryChangesOnlyTheDraft() {
        start([[set(100, 5)]])
        let live = store.active, rest = store.rest.saved, finished = store.finished
        var (edit, inline, spec) = history([set(155, 5, done: true)])
        let ex = edit.workout.exercises[0]
        inline.open(SetRef(exID: ex.id, setID: ex.sets[0].id), spec: spec, in: &edit)
        inline.act(in: &edit) { $0.step(.weight, by: 5) }
        XCTAssertEqual(edit.workout.exercises[0].sets[0].weightKg, lb(160))
        XCTAssertEqual(edit.original.exercises[0].sets[0].weightKg, lb(155))
        inline.act(in: &edit) { $0.openTyping(.reps) }
        inline.press(.digit(8))
        XCTAssertEqual(edit.workout.exercises[0].sets[0].reps, 5)
        inline.finishTyping(in: &edit)
        XCTAssertEqual(edit.result.exercises[0].sets[0].reps, 8)
        inline.undo(in: &edit)
        inline.undo(in: &edit)
        XCTAssertFalse(edit.isChanged)
        XCTAssertEqual(store.active, live)
        XCTAssertEqual(store.finished, finished)
        XCTAssertEqual(store.rest.saved, rest)
    }

    func testAnUntouchedAddedSetIsAsBefore() {
        var (edit, _, _) = history([set(155, 5, done: true)])
        let r = edit.addSet(in: edit.workout.exercises[0].id, type: .weightReps)!
        let added = edit.result.exercises[0].sets[1]
        XCTAssertEqual(added.id, r.setID)
        XCTAssertEqual(added.weightKg, lb(155))
        XCTAssertEqual(added.reps, 5)
        XCTAssertTrue(added.done)
        XCTAssertNil(added.loggedAt)
        XCTAssertTrue(edit.canSave)
    }

    func testAnAddedSetWithoutValuesIsNotStored() {
        var (edit, inline, spec) = history([])
        let r = edit.addSet(in: edit.workout.exercises[0].id, type: .weightReps)!
        XCTAssertTrue(edit.result.exercises.isEmpty)
        XCTAssertFalse(edit.canSave)
        inline.open(r, spec: spec, in: &edit)
        inline.act(in: &edit) { $0.pick("100", in: .weight) }
        // Half filled: kept on screen, and Save waits.
        XCTAssertEqual(edit.result.exercises[0].sets.count, 1)
        XCTAssertFalse(edit.canSave)
        inline.act(in: &edit) { $0.pick("5", in: .reps) }
        XCTAssertTrue(edit.canSave)
    }

    // MARK: 7. The parent keeps it

    func testOpeningAnotherExerciseSelectsItAsToday() {
        start([[set(155, 5), set(155, 5)], [set(50, 10)]])
        session.open(ref(1, 0))
        XCTAssertEqual(store.selectedExerciseID, ref(1, 0).exID)
        XCTAssertEqual(store.pickedSet, ref(1, 0))
        session.sync()
        XCTAssertEqual(session.opened?.ref, ref(1, 0))
    }

    func testBackFromAnotherExerciseReturnsToTheCurrentSet() {
        start([[set(155, 5, done: true)], [set(50, 10), set(50, 10)]])
        session.open(ref(1, 1))
        session.open(ref(0, 0))
        XCTAssertEqual(session.home, ref(1, 1))
        XCTAssertEqual(store.selectedExerciseID, ref(0, 0).exID)
        session.sync()
        XCTAssertEqual(session.opened?.ref, ref(0, 0))
        session.backToCurrent()
        XCTAssertEqual(session.opened?.ref, ref(1, 1))
        XCTAssertEqual(store.selectedExerciseID, ref(1, 1).exID)
    }

    func testChangesFromOutsideAreTakenUp() {
        start([[set(155, 5), set(150, 5)]])
        store.updateSet(ref(0, 0).exID, ref(0, 0).setID) { $0.reps = 9 }
        session.sync()
        XCTAssertEqual(session.opened?.panel.text(.reps), "9")
        store.removeSet(ref(0, 0).exID, ref(0, 0).setID)
        session.sync()
        XCTAssertEqual(session.opened?.ref, ref(0, 0))
        XCTAssertEqual(text, "150")
    }

    // MARK: 8. Nothing new is stored

    func testSaveFileVersionIsUnchanged() {
        XCTAssertEqual(SaveFile.currentVersion, 3)
        XCTAssertEqual(Mirror(reflecting: SetEntry()).children.count, 9)
    }

    // MARK: Every kind of set

    /// Steps, undoes back to the stored set, types, then logs.
    private func run(_ spec: LogType, _ exercise: String, _ stored: SetEntry, unit: WeightUnit,
                     field: FieldKind, delta: Double, typed: String, after: (SetEntry) -> Void) {
        store.settings.unit = unit
        start([[stored]], names: [exercise])
        XCTAssertEqual(store.logType(exercise), spec, exercise)
        step(field, delta)
        XCTAssertNotEqual(entry(0, 0), stored, exercise)
        session.undo()
        XCTAssertEqual(entry(0, 0), stored, exercise)
        type(typed, in: field)
        XCTAssertEqual(entry(0, 0), stored, exercise)
        XCTAssertEqual(session.log(), .logged, exercise)
        XCTAssertTrue(entry(0, 0).done, exercise)
        after(entry(0, 0))
        clock += 1
    }

    private func exercise(_ type: LogType, _ equipment: Equipment? = nil) throws -> String {
        let n = name()
        store.customExercises.append(ExerciseInfo(name: n, bodyPart: .legs, equipment: equipment ?? .other, logType: type))
        addTeardownBlock { @MainActor [store] in store!.customExercises.removeAll { $0.name == n } }
        return n
    }

    func testKilograms() throws {
        run(.weightReps, try exercise(.weightReps, .machine), SetEntry(weightKg: 60, reps: 8), unit: .kg,
            field: .weight, delta: 2.5, typed: "72.5") { XCTAssertEqual($0.weightKg, 72.5) }
    }

    func testDumbbell() throws {
        run(.weightReps, try exercise(.weightReps, .dumbbell), SetEntry(weightKg: lb(30), reps: 8), unit: .lb,
            field: .weight, delta: 5, typed: "40") { XCTAssertEqual($0.weightKg, self.lb(40)) }
    }

    func testRepsOnly() throws {
        run(.reps, try exercise(.reps), SetEntry(reps: 8), unit: .lb, field: .reps, delta: 1, typed: "12") {
            XCTAssertEqual($0.reps, 12)
            XCTAssertNil($0.weightKg)
        }
    }

    func testAssisted() throws {
        run(.assistedBodyweight, try exercise(.assistedBodyweight), SetEntry(weightKg: 20, reps: 8), unit: .kg,
            field: .weight, delta: -2.5, typed: "15") { XCTAssertEqual($0.weightKg, 15) }
    }

    func testWeighted() throws {
        run(.weightedBodyweight, try exercise(.weightedBodyweight), SetEntry(weightKg: 10, reps: 8), unit: .kg,
            field: .weight, delta: 2.5, typed: "0") { XCTAssertEqual($0.weightKg, 0) }
    }

    func testDuration() throws {
        run(.duration, try exercise(.duration), SetEntry(seconds: 60), unit: .lb, field: .seconds, delta: 15, typed: "130") {
            XCTAssertEqual($0.seconds, 90)
        }
    }

    func testDistance() throws {
        run(.distanceDuration, try exercise(.distanceDuration), SetEntry(seconds: 1500, distanceM: 5000), unit: .kg,
            field: .distance, delta: 0.1, typed: "5.5") {
            XCTAssertEqual($0.distanceM, 5500)
            XCTAssertEqual($0.seconds, 1500)
        }
    }
}
