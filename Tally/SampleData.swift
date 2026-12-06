import Foundation

/// Sample workouts the owner can add and remove from Settings. Every sample workout
/// carries `sample == true`, so clearing never touches real logs. Available in Release.
extension Store {
    var hasSampleData: Bool { finished.contains { $0.sample == true } }

    func clearSampleData() {
        finished.removeAll { $0.sample == true }
    }

    /// About ten weeks of Upper A / Lower / Upper B, three a week with a few gaps,
    /// weights in lb creeping up. Replaces any earlier sample workouts.
    func addSampleData() {
        clearSampleData()
        typealias Lift = (name: String, start: Double, inc: Double, every: Int, reps: [Int])
        let upperA: [Lift] = [
            ("Bench press", 135, 5, 2, [8, 8, 7]),
            ("Seated cable row", 120, 5, 2, [10, 10, 10]),
            ("Shoulder press", 70, 5, 3, [10, 9, 8]),
            ("Tricep pushdown", 50, 5, 3, [12, 12, 10]),
            ("Bicep curl", 25, 5, 5, [10, 10, 8]),
        ]
        let lower: [Lift] = [
            ("Leg press", 270, 10, 1, [10, 10, 10]),
            ("Romanian deadlift", 135, 10, 2, [8, 8, 8]),
            ("Leg curl", 80, 5, 3, [12, 12, 10]),
            ("Leg extension", 90, 5, 3, [12, 12, 12]),
            ("Calf raise", 135, 10, 3, [15, 15, 12]),
        ]
        let upperB: [Lift] = [
            ("Pull-up", 0, 0, 1, []),
            ("Lat pulldown", 110, 5, 2, [10, 10, 9]),
            ("Incline dumbbell press", 40, 5, 4, [10, 9, 8]),
            ("Lateral raise", 15, 5, 6, [15, 12, 12]),
            ("Face pull", 40, 5, 4, [15, 15, 15]),
        ]
        let days = [("Upper A", upperA), ("Lower", lower), ("Upper B", upperB)]
        let pullUps = [5, 5, 6, 6, 6, 7, 7, 8, 8, 8]
        let skipped: Set<Int> = [8, 16, 17]  // a few missed sessions
        let notes = [2: ("Bench press", "Paused first rep"), 13: ("Romanian deadlift", "Straps on the last set"),
                     22: ("Leg press", "Feet higher on the platform")]

        let cal = Calendar.mondayFirst
        let thisMonday = cal.startOfWeek(.now)
        let weeks = 10
        let lbPerKg = WeightUnit.lbPerKg
        var out: [Workout] = []
        for i in 0..<(weeks * 3) where !skipped.contains(i) {
            let week = i / 3, kind = i % 3
            let dayOffset = [0, 2, 4][kind]  // Mon, Wed, Fri
            guard let monday = cal.date(byAdding: .weekOfYear, value: week - (weeks - 1), to: thisMonday),
                  let day = cal.date(byAdding: .day, value: dayOffset, to: monday) else { continue }
            let start = day.addingTimeInterval(Double(18 * 3600 + ((i * 17) % 50) * 60))
            guard start < .now.addingTimeInterval(-3600) else { continue }
            let minutes = Double(48 + (i * 11) % 20)
            var w = Workout(name: days[kind].0, start: start, end: start.addingTimeInterval(minutes * 60))
            w.sample = true
            let session = i / 3
            for lift in days[kind].1 {
                var sets: [SetEntry]
                if lift.name == "Pull-up" {
                    let r = pullUps[min(session, pullUps.count - 1)]
                    sets = [r, r, max(1, r - 1)].map { SetEntry(weightKg: nil, reps: $0, done: true) }
                } else {
                    let lb = lift.start + lift.inc * Double(session / lift.every)
                    var reps = lift.reps
                    if session % lift.every == 0, session > 0 { reps[reps.count - 1] -= 1 }  // new weight, harder last set
                    sets = reps.map { SetEntry(weightKg: lb / lbPerKg, reps: $0, done: true) }
                }
                if session > 1 { sets[sets.count - 1].rpe = session % 2 == 0 ? 8 : 8.5 }
                var ex = ExerciseEntry(name: lift.name, sets: sets)
                if let n = notes[i], n.0 == lift.name { ex.note = n.1 }
                w.exercises.append(ex)
            }
            out.append(w)
        }
        finished.append(contentsOf: out)
        if !templates.contains(where: { $0.name == "Upper A" }) {
            for (name, lifts) in days {
                templates.append(Template(name: name, items: lifts.map { TemplateItem(exerciseName: $0.name, sets: 3) }))
            }
        }
        settings.unit = .lb
    }
}
