import Foundation
@testable import Tally

/// Deterministic pseudo-random numbers (SplitMix64), so a failing test fails the same way every run.
struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }

    mutating func chance(_ p: Double) -> Bool { Double(next() % 10_000) / 10_000 < p }
}

/// A history shaped like the owner's real one (673 workouts and 7,076 sets over about 2.5 years,
/// imported in lb): four or five sessions a week, every log type, lb weights stored as kg,
/// optional RPE and notes, the odd duplicate exercise in one workout, and two workouts on some days.
enum SyntheticHistory {
    static func make(years: Double = 2.5, seed: UInt64 = 42) -> [Workout] {
        var rng = SplitMix(seed: seed)
        let lifts: [(String, Double, [Int])] = [
            ("Squat", 185, [5, 5, 5]), ("Bench press", 135, [8, 8, 6]), ("Deadlift", 225, [5, 3]),
            ("Overhead press", 85, [8, 8, 7]), ("Barbell row", 115, [10, 10, 8]),
            ("Lat pulldown", 120, [12, 10, 10]), ("Bicep curl", 25, [12, 12, 10, 20]),
            ("Leg press", 270, [12, 12, 15]), ("Lateral raise", 15, [15, 15, 15]),
        ]
        let start = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let days = Int(years * 365)
        var out: [Workout] = []
        for day in 0..<days {
            guard rng.chance(5.2 / 7) else { continue }
            let sessions = rng.chance(0.04) ? 2 : 1
            for s in 0..<sessions {
                let begin = start.addingTimeInterval(Double(day) * 86_400 + Double(17 * 3600 + s * 4 * 3600 + rng.int(0...3000)))
                var w = Workout(name: ["Upper A", "Lower", "Upper B", "Evening workout"][rng.int(0...3)], start: begin,
                                end: begin.addingTimeInterval(Double(rng.int(2400...5400))))
                for _ in 0..<rng.int(3...5) {
                    let (name, base, reps) = lifts[rng.int(0...lifts.count - 1)]
                    let lb = base + Double(day / 21) * 5 + Double(rng.int(-2...2)) * 5
                    var ex = ExerciseEntry(name: name, note: rng.chance(0.05) ? "Paused reps\nfelt good" : "")
                    ex.sets = reps.map { r in
                        SetEntry(weightKg: WeightUnit.lb.toKg(max(5, lb)), reps: r,
                                 rpe: rng.chance(0.3) ? [7, 7.5, 8, 8.5, 9][rng.int(0...4)] : nil, done: true,
                                 loggedAt: rng.chance(0.5) ? begin.addingTimeInterval(Double(rng.int(60...4000))) : nil)
                    }
                    w.exercises.append(ex)
                }
                if rng.chance(0.3) {
                    w.exercises.append(ExerciseEntry(name: "Pull-up", sets: [8, 7, 6].map { SetEntry(reps: $0, done: true) }))
                }
                if rng.chance(0.15) {
                    w.exercises.append(ExerciseEntry(name: "Treadmill", sets: [
                        SetEntry(seconds: rng.int(900...2400), distanceM: Double(rng.int(2000...6000)) + 0.4, done: true)]))
                }
                if rng.chance(0.1) {
                    w.exercises.append(ExerciseEntry(name: "Plank", sets: [SetEntry(seconds: rng.int(30...120), done: true)]))
                }
                out.append(w)
            }
        }
        return out
    }
}
