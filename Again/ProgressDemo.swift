#if DEBUG
import Foundation

extension Store {
    /// -demoProgress: the sessions of design P01, P11 and G01-G12, one exercise per case, up to yesterday.
    /// Use with -demoData -tab progress -exercise "<name>".
    func seedProgressDemo() {
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: .now))!
        func lb(_ v: Double) -> Double { WeightUnit.lb.toKg(v) }
        func lift(_ weight: Double, _ reps: [Int]) -> [SetEntry] { reps.map { SetEntry(weightKg: lb(weight), reps: $0, done: true) } }
        func workout(_ name: String, _ daysAgo: Int, _ hour: Double, _ exercises: [(String, [SetEntry])]) -> Workout {
            let start = cal.date(byAdding: .day, value: -daysAgo, to: yesterday)!.addingTimeInterval(hour * 3600)
            var w = Workout(name: name, start: start, end: start.addingTimeInterval(40 * 60))
            w.exercises = exercises.map { ExerciseEntry(name: $0.0, sets: $0.1) }
            return w
        }
        var out: [Workout] = []
        for i in 0..<4 {
            let w = Double(i) * 5
            out.append(workout("Upper Body", 21 - 7 * i, 12, [
                ("Bench press", lift(120 + w, [5, 5, 5])),
                ("Barbell row", lift(135, [[5, 4, 4, 4], [5, 5, 5, 4], [5, 5, 5, 5], [6, 5, 5, 5]][i])),
                ("Push-up", [[10, 9, 8], [12, 10, 9], [11, 10, 9], [14, 12, 10]][i].map { SetEntry(reps: $0, done: true) }),
                ("Plank", [[60, 50], [75, 60], [70, 60], [90, 75, 60]][i].map { SetEntry(seconds: $0, done: true) }),
                ("Running", [SetEntry(seconds: [1180, 1500, 1410, 1700][i],
                                      distanceM: WeightUnit.lb.toMetres([2.1, 2.7, 2.5, 3.1][i]), done: true)]),
                ("Weighted dip", lift([10, 10, 15, 15][i], [8, 7])),
                // The same every time (G11), and a weighted exercise never done with a weight: only reps.
                ("Pull-up", [10, 10].map { SetEntry(reps: $0, done: true) }),
                ("Weighted pull-up", [[6, 5], [7, 6], [7, 7], [8, 7]][i].map { SetEntry(reps: $0, done: true) }),
                ("Assisted pull-up", lift(45 - w, [6, 6])),
                // Nothing in the 1-10 range (G12), and an estimate missing from the newest session only.
                ("Deadlift", lift(125 + w, [14, 12])),
                ("Squat", lift(185 + w, i == 3 ? [12, 12] : [5, 5])),
            ]))
        }
        // Two on one day (G09, G10), and one done once (P03).
        out.append(workout("Evening press", 14, 18, [("Overhead press", lift(80, [5, 5]))]))
        out.append(workout("Evening press", 7, 18, [("Overhead press", lift(85, [5, 5]))]))
        out.append(workout("Morning press", 0, 7 + 1.0 / 6, [("Overhead press", lift(90, [5, 5]))]))
        out.append(workout("Evening press", 0, 18.25, [("Overhead press", lift(95, [5, 5])), ("Bicep curl", lift(25, [10, 10]))]))
        // Older than a month (P04).
        out.append(workout("Leg day", 80, 18, [("Leg press", lift(270, [10, 10]))]))
        finished = out
        settings.unit = .lb
    }
}
#endif
