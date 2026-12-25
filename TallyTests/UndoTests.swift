import XCTest
@testable import Tally

/// Undo after removing a set puts back that set only (#49).
///
/// These use the app's own Store, so they write the test host's tally.json on the simulator.
/// Each test sets up its own workout and puts back what was there.
@MainActor
final class UndoTests: XCTestCase {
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

    private func start() -> UUID {
        var w = Workout(name: "Test", start: .now)
        w.exercises = [ExerciseEntry(name: "Squat", sets: [
            SetEntry(weightKg: 100, reps: 5, done: true),
            SetEntry(weightKg: 100, reps: 5),
            SetEntry(weightKg: 100, reps: 5),
        ])]
        store.active = w
        return w.exercises[0].id
    }

    func testUndoKeepsSetsLoggedAfterTheRemoval() throws {
        let ex = start()
        let before = try XCTUnwrap(store.exercise(ex))
        let removed = before.sets[1]
        store.removeSet(ex, removed.id)
        // Within the five seconds the toast shows: log the next set.
        let next = try XCTUnwrap(store.exercise(ex)?.sets[1].id)
        store.updateSet(ex, next) { $0.reps = 6; $0.done = true }

        store.restoreSet(removed, at: 1, in: before)

        let after = try XCTUnwrap(store.exercise(ex))
        XCTAssertEqual(after.sets.map(\.id), before.sets.map(\.id))
        XCTAssertEqual(after.sets[2].reps, 6)
        XCTAssertTrue(after.sets[2].done)
    }

    func testUndoTwiceDoesNotDuplicate() throws {
        let ex = start()
        let before = try XCTUnwrap(store.exercise(ex))
        store.removeSet(ex, before.sets[0].id)
        store.restoreSet(before.sets[0], at: 0, in: before)
        store.restoreSet(before.sets[0], at: 0, in: before)
        XCTAssertEqual(store.exercise(ex)?.sets.map(\.id), before.sets.map(\.id))
    }

    func testUndoAfterLaterSetsWereRemovedClampsTheIndex() throws {
        let ex = start()
        let before = try XCTUnwrap(store.exercise(ex))
        store.removeSet(ex, before.sets[2].id)
        store.removeSet(ex, before.sets[1].id)
        store.restoreSet(before.sets[2], at: 2, in: before)
        XCTAssertEqual(store.exercise(ex)?.sets.map(\.id), [before.sets[0].id, before.sets[2].id])
    }

    func testUndoWhenTheExerciseIsGoneBringsItBack() throws {
        let ex = start()
        let before = try XCTUnwrap(store.exercise(ex))
        store.removeSet(ex, before.sets[1].id)
        store.removeExercise(ex)
        store.restoreSet(before.sets[1], at: 1, in: before)
        XCTAssertEqual(store.exercise(ex)?.sets.map(\.id), before.sets.map(\.id))
    }
}
