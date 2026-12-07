import XCTest
@testable import Tally

/// Editing a finished workout writes back only what the owner changed (#50).
final class WorkoutEditTests: XCTestCase {
    private func types(_ name: String) -> LogType {
        switch name {
        case "Treadmill": .distanceDuration
        case "Plank": .duration
        case "Pull-up": .reps
        default: .weightReps
        }
    }

    private func sample() -> Workout {
        var w = Workout(name: " Leg day ", start: Date(timeIntervalSinceReferenceDate: 786_898_800))
        w.exercises = [
            ExerciseEntry(name: "Squat", sets: [
                SetEntry(weightKg: WeightUnit.lb.toKg(225), reps: 5, rpe: 8.5, done: true),
                SetEntry(weightKg: 102.0582938, reps: 5, done: true),
                SetEntry(weightKg: 60, reps: nil, done: true),  // imported with no reps
            ]),
            ExerciseEntry(name: "Treadmill", sets: [SetEntry(seconds: 1690, distanceM: 5234, done: true)]),
            ExerciseEntry(name: "Plank", sets: [SetEntry(seconds: 75, done: true)]),
        ]
        return w
    }

    private func apply(_ w: Workout, _ unit: WeightUnit, _ change: (inout WorkoutEdit.Texts) -> Void) -> Workout {
        let original = WorkoutEdit.texts(for: w, unit: unit)
        var edited = original
        change(&edited)
        return WorkoutEdit.apply(w, edited: edited, original: original, unit: unit, type: types)
    }

    func testSavingWithoutChangesKeepsEveryValueExactly() {
        for unit in WeightUnit.allCases {
            let w = sample()
            let saved = apply(w, unit) { _ in }
            XCTAssertEqual(saved.exercises, w.exercises, "unit \(unit)")
            XCTAssertEqual(saved.name, "Leg day")
        }
    }

    func testOnlyTheEditedFieldChanges() {
        let w = sample()
        let target = w.exercises[0].sets[1].id
        let saved = apply(w, .kg) { $0[target]?[.reps] = "6" }
        XCTAssertEqual(saved.exercises[0].sets[1].reps, 6)
        XCTAssertEqual(saved.exercises[0].sets[1].weightKg, 102.0582938)  // shown as "102.06", not rewritten
        XCTAssertEqual(saved.exercises[1].sets[0].distanceM, 5234)         // shown as "5.23", not rewritten
        XCTAssertEqual(saved.exercises[0].sets[0], w.exercises[0].sets[0])
    }

    func testEditedValuesConvertFromTheDisplayUnit() {
        let w = sample()
        let a = w.exercises[0].sets[0].id, run = w.exercises[1].sets[0].id, plank = w.exercises[2].sets[0].id
        let saved = apply(w, .lb) {
            $0[a]?[.weight] = "230"
            $0[run]?[.distance] = "3,5"
            $0[plank]?[.seconds] = "1:30"
        }
        XCTAssertEqual(saved.exercises[0].sets[0].weightKg!, 230 / WeightUnit.lbPerKg, accuracy: 1e-9)
        XCTAssertEqual(saved.exercises[1].sets[0].distanceM!, 3.5 * 1609.344, accuracy: 1e-9)
        XCTAssertEqual(saved.exercises[1].sets[0].seconds, 1690)
        XCTAssertEqual(saved.exercises[2].sets[0].seconds, 90)
    }

    func testClearingTheLastFieldDropsOnlyThatSet() {
        let w = sample()
        let a = w.exercises[0].sets[0].id, plank = w.exercises[2].sets[0].id
        let saved = apply(w, .kg) {
            $0[a]?[.reps] = ""
            $0[plank]?[.seconds] = ""
        }
        XCTAssertEqual(saved.exercises.map(\.name), ["Squat", "Treadmill"])
        // The untouched set without reps (from an import) stays.
        XCTAssertEqual(saved.exercises[0].sets.map(\.id), w.exercises[0].sets.dropFirst().map(\.id))
    }

    func testSetsRemovedInTheSheetStayRemoved() {
        var w = sample()
        let original = WorkoutEdit.texts(for: w, unit: .kg)
        w.exercises[1].sets.removeAll()
        let saved = WorkoutEdit.apply(w, edited: original, original: original, unit: .kg, type: types)
        XCTAssertEqual(saved.exercises.map(\.name), ["Squat", "Plank"])
    }

    func testLargeHistoryOpenAndSaveIsLossless() {
        for w in SyntheticHistory.make(years: 0.5) {
            for unit in WeightUnit.allCases {
                XCTAssertEqual(apply(w, unit) { _ in }.exercises, w.exercises)
            }
        }
    }
}
