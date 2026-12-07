import XCTest
@testable import Tally

/// A set can't be logged without its last field: reps, or time for timed work (#54).
@MainActor
final class LogSetTests: XCTestCase {
    private var store: Store!
    private var saved: Workout?

    override func setUp() async throws {
        store = Store()
        saved = store.active
    }

    override func tearDown() async throws {
        store.active = saved
        store = nil
    }

    /// An exercise with no history, so nothing fills the set from last time.
    private func start(_ sets: [SetEntry]) -> UUID {
        var w = Workout(name: "Test", start: .now)
        w.exercises = [ExerciseEntry(name: "Data test lift \(UUID().uuidString)", sets: sets)]
        store.active = w
        return w.exercises[0].id
    }

    func testEmptySetIsNotLogged() throws {
        let ex = start([SetEntry()])
        let id = try XCTUnwrap(store.exercise(ex)?.sets[0].id)
        XCTAssertFalse(store.toggleDone(ex, id))
        XCTAssertEqual(store.exercise(ex)?.sets[0], SetEntry(id: id))
        XCTAssertFalse(store.logCurrentSet(ex))
        XCTAssertEqual(store.exercise(ex)?.sets[0].done, false)
    }

    func testWeightWithoutRepsIsNotLogged() throws {
        let ex = start([SetEntry(weightKg: 60)])
        let id = try XCTUnwrap(store.exercise(ex)?.sets[0].id)
        XCTAssertFalse(store.toggleDone(ex, id))
        XCTAssertEqual(store.exercise(ex)?.sets[0].done, false)
        XCTAssertNil(store.exercise(ex)?.sets[0].loggedAt)
    }

    func testRepsAloneAreLogged() throws {
        let ex = start([SetEntry(reps: 8)])
        let id = try XCTUnwrap(store.exercise(ex)?.sets[0].id)
        XCTAssertTrue(store.toggleDone(ex, id))
        XCTAssertEqual(store.exercise(ex)?.sets[0].done, true)
    }

    func testSetAboveFillsTheEmptySet() throws {
        let ex = start([SetEntry(weightKg: 60, reps: 8, done: true), SetEntry()])
        let id = try XCTUnwrap(store.exercise(ex)?.sets[1].id)
        XCTAssertTrue(store.toggleDone(ex, id))
        let s = try XCTUnwrap(store.exercise(ex)?.sets[1])
        XCTAssertEqual(s.weightKg, 60)
        XCTAssertEqual(s.reps, 8)
        XCTAssertTrue(s.done)
    }

    func testUnloggingStillWorks() throws {
        let ex = start([SetEntry(weightKg: 60, reps: 8, done: true)])
        let id = try XCTUnwrap(store.exercise(ex)?.sets[0].id)
        XCTAssertFalse(store.toggleDone(ex, id))
        XCTAssertEqual(store.exercise(ex)?.sets[0].done, false)
    }

    func testRuleByLogType() {
        XCTAssertFalse(Lift.isLoggable(SetEntry(weightKg: 20), .weightReps))
        XCTAssertFalse(Lift.isLoggable(SetEntry(weightKg: 20, reps: 0), .weightedBodyweight))
        XCTAssertTrue(Lift.isLoggable(SetEntry(reps: 5), .assistedBodyweight))
        XCTAssertTrue(Lift.isLoggable(SetEntry(reps: 5), .reps))
        XCTAssertFalse(Lift.isLoggable(SetEntry(), .duration))
        XCTAssertTrue(Lift.isLoggable(SetEntry(seconds: 60), .duration))
        XCTAssertFalse(Lift.isLoggable(SetEntry(distanceM: 5000), .distanceDuration))
        XCTAssertTrue(Lift.isLoggable(SetEntry(seconds: 1500, distanceM: 5000), .distanceDuration))
    }
}
