import Observation
import XCTest
@testable import Again

/// The rest under a logged set: its length per exercise, its plates, how long it shows, and the real
/// rest between two sets.
@MainActor
final class RestTests: XCTestCase {
    private var dir: URL!
    private var store: Store!
    private var session: LiveSetSession!
    private var said: [String] = []
    private let say = Speech.say
    private let suite = "RestTests"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("rest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = SaveFile(directory: dir)
        try file.write(Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: []))
        store = Store(file: file)
        store.rest.askedPermission = true
        Speech.say = { [unowned self] in said.append($0) }
        let sets = (0..<3).map { _ in SetEntry(weightKg: 60, reps: 5) }
        store.active = Workout(name: "Live", start: .now, exercises: [ExerciseEntry(name: "Bench press", sets: sets)])
        session = LiveSetSession(store: store, defaults: defaults)
        session.sync()
    }

    override func tearDown() async throws {
        store.rest.skip()
        session = nil
        store = nil
        Speech.say = say
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: dir)
    }

    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    private var exID: UUID { store.active!.exercises[0].id }
    private func setID(_ i: Int) -> UUID { store.active!.exercises[0].sets[i].id }

    /// The running rest runs out at once: a rest of no length in its place, for the same set.
    private func runOut() async throws {
        let anchor = try XCTUnwrap(store.rest.anchor)
        store.rest.start(seconds: 0, anchor: anchor)
        for _ in 0..<100 where store.rest.isActive { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(store.rest.isActive)
    }

    func testTheRestShowsWhileARestRunsWithTheSetOpened() {
        XCTAssertFalse(store.showsRest)
        XCTAssertEqual(session.log(), .logged)
        XCTAssertNotNil(session.opened, "the next set is open")
        XCTAssertTrue(store.showsRest)
        XCTAssertFalse(store.rest.isOver)
    }

    func testARestThatRanOutStaysOverAlsoAfterReturningToTheWorkout() async throws {
        RestLength.store(1, store.exerciseKey("Bench press"), in: defaults)
        XCTAssertEqual(session.log(), .logged)
        try await Task.sleep(for: .seconds(1.6))
        XCTAssertFalse(store.rest.isActive)
        XCTAssertTrue(store.rest.isOver)
        XCTAssertTrue(store.showsRest)
        XCTAssertTrue(store.rest.finishedRecently(), "the other tabs' bar says it too")
        store.rest.acknowledgeFinish()
        XCTAssertFalse(store.rest.finishedRecently())
        XCTAssertTrue(store.showsRest)
    }

    func testClosingTakesOverAway() async throws {
        session.log()
        try await runOut()
        store.rest.dismissOver()
        XCTAssertFalse(store.showsRest)
        XCTAssertFalse(store.rest.finishedRecently())
    }

    func testASkippedRestIsNotOver() {
        session.log()
        store.rest.skip()
        XCTAssertFalse(store.rest.isOver)
        XCTAssertFalse(store.showsRest)
    }

    func testTheNextLogReplacesOver() async throws {
        session.log()
        try await runOut()
        XCTAssertTrue(store.rest.isOver)
        XCTAssertEqual(session.logRow(SetRef(exID: exID, setID: setID(1))), .logged)
        XCTAssertFalse(store.rest.isOver)
        XCTAssertTrue(store.rest.isActive)
        XCTAssertEqual(store.rest.anchor, setID(1))
    }

    func testUndoOfTheLogTakesOverAway() async throws {
        session.log()
        try await runOut()
        session.undoLog()
        XCTAssertFalse(store.showsRest)
        XCTAssertNil(store.rest.overAnchor)
    }

    func testUndoOfTheLogStopsItsRunningRestWithoutOver() {
        session.log()
        session.undoLog()
        XCTAssertFalse(store.showsRest)
        XCTAssertNil(store.rest.overAnchor)
    }

    func testUnloggingOrRemovingTheSetTakesOverAwayAnotherSetDoesNot() async throws {
        session.log()
        try await runOut()
        store.removeSet(exID, setID(2))
        XCTAssertTrue(store.rest.isOver)
        store.markIncomplete(exID, setID(0))
        XCTAssertFalse(store.showsRest)

        session.sync()
        // Not `log`: a second tap this soon is ignored.
        XCTAssertEqual(session.logRow(SetRef(exID: exID, setID: setID(1))), .logged)
        try await runOut()
        store.removeSet(exID, try XCTUnwrap(store.rest.overAnchor))
        XCTAssertFalse(store.showsRest)
    }

    func testFinishingLeavesNoOver() async throws {
        session.log()
        try await runOut()
        let saved = await store.finish()
        XCTAssertNotNil(saved)
        XCTAssertFalse(store.rest.isOver)
        XCTAssertFalse(store.showsRest)
    }

    func testDiscardingLeavesNoOver() async throws {
        session.log()
        try await runOut()
        let gone = await store.discard()
        XCTAssertTrue(gone)
        XCTAssertFalse(store.rest.isOver)
        XCTAssertFalse(store.showsRest)
    }

    func testANewWorkoutLeavesNoOver() async throws {
        session.log()
        try await runOut()
        store.begin(name: "Next", items: [("Squat", 3)])
        XCTAssertFalse(store.rest.isOver)
        XCTAssertFalse(store.showsRest)
    }

    func testRestSetToOffLeavesNoOver() async throws {
        session.log()
        try await runOut()
        store.settings.restSeconds = 0
        XCTAssertFalse(store.showsRest)
        store.settings.restSeconds = 90
        XCTAssertFalse(store.showsRest, "it does not come back")
    }

    func testARestThatRunsOutAfterOffWasChosenIsNotShown() async throws {
        session.log()
        store.settings.restSeconds = 0
        XCTAssertTrue(store.showsRest, "the running rest stays")
        try await runOut()
        XCTAssertFalse(store.showsRest)
    }

    // MARK: Length per exercise

    func testStartValuesFromTheCatalogue() {
        let expected: [String: Int?] = [
            "Squat": 180, "Front squat": 180, "Deadlift": 180, "Romanian deadlift": 180, "Trap bar deadlift": 180,
            "Bench press": 180, "Incline bench press": 180, "Overhead press": 180, "Barbell row": 180, "Pendlay row": 180,
            "Upright row": 120, "Hip thrust": 120, "Leg press": 120, "Lat pulldown": 120, "Dumbbell bench press": 120,
            "Barbell curl": 90, "Lateral raise": 90, "Leg extension": 90, "Leg curl": 90, "Tricep pushdown": 90,
            "Pec deck": 90, "Face pull": 90, "Calf raise": 90, "Pull-up": 60, "Crunch": 60, "Plank": 60,
            "Running": nil, "Yoga": nil,
        ]
        for (name, seconds) in expected {
            let info = Library.byKey[name.lowercased()]
            XCTAssertNotNil(info, name)
            XCTAssertEqual(info.flatMap(RestLength.start), seconds, name)
        }
        for info in Library.builtIn {
            XCTAssertTrue([nil, 60, 90, 120, 180].contains(RestLength.start(info)), info.name)
        }
    }

    func testAnUnknownExerciseTakesTheSetting() {
        store.settings.restSeconds = 75
        store.addExercises(["My own lift"])
        XCTAssertEqual(store.restLength(store.active!.exercises[1].id), 75)
    }

    func testEverySetRestsTheSameAndTheChoiceIsRememberedNotSaved() async throws {
        session.log()
        XCTAssertEqual(store.rest.initial, 180)
        XCTAssertEqual(store.restChoice, 180)
        store.chooseRest(120)
        XCTAssertEqual(store.rest.initial, 120)
        XCTAssertEqual(store.restChoice, 120)
        store.rest.skip()
        session.log()
        XCTAssertEqual(store.rest.initial, 120)
        // A later run of the app: only what UserDefaults holds.
        let later = Store(file: SaveFile(directory: dir.appendingPathComponent("other")))
        later.restDefaults = defaults
        later.active = store.active
        XCTAssertEqual(later.restLength(exID), 120)
        store.flushSave()
        let text = try String(contentsOf: dir.appendingPathComponent("again.json"), encoding: .utf8)
        XCTAssertFalse(text.contains("restSeconds.bench"))
    }

    func testTheChosenChipIsRedrawn() {
        session.log()
        var redraw = false
        withObservationTracking { _ = store.restChoice } onChange: { redraw = true }
        store.chooseRest(120)
        XCTAssertTrue(redraw)
        XCTAssertEqual(store.restChoice, 120)
    }

    func testAChoiceDuringARunCountsFromItsStart() {
        session.log()
        store.rest.adjust(by: -15)
        XCTAssertEqual(store.rest.remaining(), 165, accuracy: 1)
        // 0 s have passed, the -15 included in both.
        store.chooseRest(90)
        XCTAssertEqual(store.rest.remaining(), 90, accuracy: 1)
    }

    func testAShorterChoiceThanWhatHasPassedEndsTheRest() async throws {
        session.log()
        store.rest.start(seconds: 180, anchor: setID(0))
        try await Task.sleep(for: .milliseconds(1100))
        store.rest.setLength(1)
        XCTAssertTrue(store.rest.isOver)
    }

    func testTheWalkToTheNextExerciseIsThreeMinutesAndItsChoiceIsNotKept() {
        store.addExercises(["Leg curl"])
        session.sync()
        for i in 0..<3 { XCTAssertEqual(session.logRow(SetRef(exID: exID, setID: setID(i))), .logged) }
        XCTAssertTrue(store.leavesExercise(exID))
        XCTAssertEqual(store.rest.initial, 180)
        XCTAssertEqual(store.restLength(store.active!.exercises[1].id), 90, "its own length")
        store.chooseRest(60)
        XCTAssertEqual(store.rest.initial, 60)
        XCTAssertEqual(store.restChoice, 60)
        XCTAssertNil(RestLength.chosen(store.exerciseKey("Bench press"), in: defaults))
    }

    func testAfterTheLastSetOfTheWorkoutTheExercisesOwnLength() {
        RestLength.store(90, store.exerciseKey("Bench press"), in: defaults)
        for i in 0..<3 { _ = session.logRow(SetRef(exID: exID, setID: setID(i))) }
        XCTAssertEqual(store.rest.initial, 90)
    }

    func testRestOffStartsNone() {
        store.settings.restSeconds = 0
        session.log()
        XCTAssertFalse(store.rest.isActive)
        XCTAssertFalse(store.showsRest)
    }

    // MARK: Plates, over, relaunch

    func testPlatesFillAsTheRestPasses() {
        XCTAssertEqual(RestPlates.filled(passed: 0, over: false), 1)
        XCTAssertEqual(RestPlates.filled(passed: 0.4, over: false), 7)
        XCTAssertEqual(RestPlates.filled(passed: 1, over: false), 16)
        XCTAssertEqual(RestPlates.filled(passed: 0, over: true), 16)
    }

    func testOverCountsUpFromTheEnd() async throws {
        session.log()
        try await runOut()
        let since = try XCTUnwrap(store.rest.overSince)
        XCTAssertEqual(store.rest.overFor(at: since.addingTimeInterval(20.4)), 20)
        XCTAssertEqual(store.rest.clockText(at: since.addingTimeInterval(20.4)), "+0:20")
        store.rest.restart()
        XCTAssertTrue(store.rest.isActive)
        XCTAssertNil(store.rest.overSince)
    }

    func testARunningRestComesBackAfterARelaunch() {
        session.log()
        let saved = store.rest.saved
        let again = RestTimer()
        again.askedPermission = true
        again.restore(saved, orOver: true)
        XCTAssertEqual(again.anchor, setID(0))
        XCTAssertEqual(again.remaining(), 180, accuracy: 1)
        again.skip()
    }

    func testARestThatEndedWhileTheAppWasClosedComesBackOver() async throws {
        store.rest.start(seconds: 1, anchor: setID(0))
        let saved = store.rest.saved
        store.rest.skip()
        try await Task.sleep(for: .milliseconds(1100))
        let again = RestTimer()
        again.restore(saved)
        XCTAssertFalse(again.isOver, "an undo doesn't bring a passed one back")
        again.restore(saved, orOver: true)
        XCTAssertTrue(again.isOver)
        XCTAssertEqual(again.overAnchor, setID(0))
    }

    // MARK: The real rest

    func testTheRealRestBetweenTwoLoggedSets() {
        let t = Date.now
        func set(_ after: TimeInterval?, done: Bool = true) -> SetEntry {
            var s = SetEntry(weightKg: 60, reps: 5, done: done)
            s.loggedAt = after.map { t.addingTimeInterval($0) }
            return s
        }
        XCTAssertEqual(RealRest.seconds(set(0), set(200)), 200)
        XCTAssertEqual(RealRest.seconds(set(0), set(5)), 5)
        XCTAssertNil(RealRest.seconds(set(0), set(4)))
        XCTAssertEqual(RealRest.seconds(set(0), set(1800)), 1800)
        XCTAssertNil(RealRest.seconds(set(0), set(1801)))
        XCTAssertNil(RealRest.seconds(set(nil), set(100)))
        XCTAssertNil(RealRest.seconds(set(0), set(nil)))
        XCTAssertNil(RealRest.seconds(set(100), set(0)))
        XCTAssertNil(RealRest.seconds(set(0), set(100, done: false)))
    }
}
