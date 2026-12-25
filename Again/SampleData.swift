import Foundation

/// Sample workouts the owner can add and remove from Settings. Every sample workout
/// carries `sample == true`, so clearing never touches real logs. Available in Release.
extension Store {
    var hasSampleData: Bool { finished.contains { $0.sample == true } }

    /// Settings > Clear sample data, disk first. False when the write failed: nothing was removed.
    func clearSamples() async -> Bool {
        await change { $0.finished.removeAll { $0.sample == true } }
    }

    /// Settings > Add sample workouts, disk first. Replaces earlier samples, so never twice.
    func addSamples() async -> Bool {
        let new = Self.samples()
        return await change { Self.put(new, in: &$0) }
    }

    /// The same for the launch flag -addSampleData, in lb as the samples are.
    func addSampleData() {
        var s = snapshot
        Self.put(Self.samples(), in: &s)
        finished = s.finished
        templates = s.templates
        settings.unit = .lb
    }

    private static func put(_ new: (workouts: [Workout], templates: [Template]), in s: inout Snapshot) {
        s.finished.removeAll { $0.sample == true }
        s.finished += new.workouts
        if !s.templates.contains(where: { $0.name == "Upper A" }) { s.templates += new.templates }
    }

    /// About ten weeks of Upper A / Lower / Upper B, three a week with a few gaps,
    /// weights in lb creeping up.
    private static func samples() -> (workouts: [Workout], templates: [Template]) {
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
        return (out, days.map { name, lifts in
            Template(name: name, items: lifts.map { TemplateItem(exerciseName: $0.name, sets: 3) })
        })
    }
}

#if DEBUG
extension Store {
    /// -demoHistory: the design's made-up days: two workouts on the last 15th (one of 20 sets), one of
    /// every log type on the 13th, one past midnight on the 10th.
    func addDemoHistory() {
        let cal = Calendar.current
        var month = Date.now.startOfMonth
        if cal.component(.day, from: .now) < 16 { month = cal.date(byAdding: .month, value: -1, to: month) ?? month }
        func at(_ day: Int, _ h: Int, _ m: Int) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: day - 1, to: month)!)!
        }
        func lb(_ v: Double, _ reps: Int, rpe: Double? = nil) -> SetEntry {
            SetEntry(weightKg: WeightUnit.lb.toKg(v), reps: reps, rpe: rpe, done: true)
        }
        func workout(_ name: String, _ start: Date, minutes: Double?, _ exercises: [ExerciseEntry]) -> Workout {
            Workout(name: name, start: start, end: minutes.map { start.addingTimeInterval($0 * 60) }, exercises: exercises)
        }
        let row = ExerciseEntry(name: "Barbell row", sets: [lb(95, 8), lb(95, 8)])
        customExercises = [ExerciseInfo(name: "Incline Chest-Supported Dumbbell Row Demo", bodyPart: .back, equipment: .dumbbell)]
        finished = [
            workout("Upper Body", at(9, 7, 0), minutes: 30, [ExerciseEntry(name: "Bench press", sets: [lb(135, 5), lb(135, 5), lb(135, 5)]), row]),
            workout("Night squats", at(10, 23, 45), minutes: 35, [ExerciseEntry(name: "Squat", sets: [lb(185, 5), lb(185, 5)])]),
            workout("Mixed session", at(13, 16, 0), minutes: nil, [
                ExerciseEntry(name: "Overhead press", sets: [lb(75, 5)]),
                ExerciseEntry(name: "Push-up", sets: [SetEntry(reps: 12, done: true)]),
                ExerciseEntry(name: "Plank", sets: [SetEntry(seconds: 90, done: true)]),
                ExerciseEntry(name: "Running", sets: [SetEntry(seconds: 1700, distanceM: 3.1 * 1609.344, done: true)]),
                ExerciseEntry(name: "Weighted dip", sets: [lb(15, 8)]),
                ExerciseEntry(name: "Assisted pull-up", sets: [lb(30, 6)]),
            ]),
            workout("Upper Body", at(15, 7, 10), minutes: 28, [
                ExerciseEntry(name: "Bench press", note: "Pause at the bottom.", sets: [lb(135, 5), lb(135, 5), lb(135, 6, rpe: 8)]), row]),
            workout("Evening rows", at(15, 18, 15), minutes: 36, [
                ExerciseEntry(name: "Incline Chest-Supported Dumbbell Row Demo", sets: (0..<20).map { _ in lb(35, 8) })]),
        ]
        settings.unit = .lb
    }
}
#endif
