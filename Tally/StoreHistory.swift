import Foundation

/// Derived facts about finished workouts, rebuilt whenever `finished` changes.
/// Records are not here: they come from `RecordIndex` (`Store.records`).
struct HistoryStats {
    /// Lower-cased exercise name -> (workouts it appears in, last date, name as last written).
    var usage: [String: (count: Int, last: Date, name: String)] = [:]

    init(_ finished: [Workout], type: (String) -> LogType) {
        for w in finished.sorted(by: { $0.start < $1.start }) {
            var names: [String: String] = [:]
            for e in w.exercises { names[e.name.lowercased()] = names[e.name.lowercased()] ?? e.name }
            for (key, name) in names {
                let u = usage[key]
                usage[key] = ((u?.count ?? 0) + 1, w.start, name)
            }
        }
    }
}

/// One exercise as it was done in one workout.
struct ExerciseSession: Identifiable {
    var id: UUID { workoutID }
    var workoutID: UUID
    var date: Date
    var sets: [SetEntry]

    /// Same rule as records: sets of 1–10 reps only.
    var bestE1RM: Double { sets.compactMap(RecordIndex.e1RM).max() ?? 0 }
    var heaviest: Double { sets.compactMap(\.weightKg).max() ?? 0 }
    var volume: Double { Lift.volume(sets) }
    var bestReps: Int { sets.compactMap(\.reps).max() ?? 0 }
    var totalReps: Int { sets.compactMap(\.reps).reduce(0, +) }
    var longestSeconds: Int { sets.compactMap(\.seconds).max() ?? 0 }
    var furthestM: Double { sets.compactMap(\.distanceM).max() ?? 0 }
    /// Least assistance on a set with reps.
    var leastAssist: Double { sets.filter { ($0.reps ?? 0) > 0 }.compactMap(\.weightKg).min() ?? 0 }
}

extension Calendar {
    /// Gregorian-style calendar with weeks starting on Monday.
    static let mondayFirst: Calendar = {
        var c = Calendar.current
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 1
        return c
    }()

    func startOfWeek(_ d: Date) -> Date {
        dateInterval(of: .weekOfYear, for: d)?.start ?? startOfDay(for: d)
    }
}

extension Store {
    var stats: HistoryStats {
        let f = finished  // registers observation even when the cache is warm
        if let c = statsCache { return c }
        let c = HistoryStats(f, type: Self.logTypes(customExercises))
        statsCache = c
        return c
    }

    /// Every record, from one index (docs/data-rules.md, rule 6). Rebuilt after any change to
    /// `finished` or the custom exercises (about 0.1 s for 2.5 years on the simulator).
    var records: RecordIndex {
        let f = finished, custom = customExercises  // register observation even when warm
        if let r = recordCache { return r }
        let r = RecordIndex.build(f, type: Self.logTypes(custom), key: Self.exerciseKeys(custom))
        recordCache = r
        return r
    }

    /// The exercise's identity for records (`ExerciseKey`), given the owner's custom exercises.
    func exerciseKey(_ name: String) -> String {
        ExerciseKey.of(name, custom: Set(customExercises.map(\.id)))
    }

    nonisolated static func logTypes(_ custom: [ExerciseInfo]) -> (String) -> LogType {
        let byKey = Dictionary(custom.map { ($0.id, $0.type) }, uniquingKeysWith: { a, _ in a })
        return { name in
            let k = name.lowercased()
            return byKey[k] ?? Library.byKey[k]?.type ?? .weightReps
        }
    }

    nonisolated static func exerciseKeys(_ custom: [ExerciseInfo]) -> (String) -> String {
        let names = Set(custom.map(\.id))
        return { ExerciseKey.of($0, custom: names) }
    }

    // MARK: History queries

    var historyNewestFirst: [Workout] { finished.sorted { $0.start > $1.start } }

    func workout(_ id: UUID) -> Workout? { finished.first { $0.id == id } }

    /// The sets in this workout that set a record (at most one per exercise).
    func prSetIDs(_ w: Workout) -> Set<UUID> { Set(records.events(w.id).map(\.set.id)) }

    func prCount(_ w: Workout) -> Int { records.events(w.id).count }

    /// Weight moved in the workout, leaving out assisted, timed and distance work.
    func volumeKg(_ w: Workout) -> Double {
        w.exercises.reduce(0) { $0 + Lift.volume($1.sets, logType($1.name)) }
    }

    var thisWeekCount: Int {
        let cal = Calendar.mondayFirst
        let start = cal.startOfWeek(.now)
        return finished.filter { $0.start >= start }.count
    }

    /// Workouts per Monday-start week, oldest first, ending with the current week.
    func weeklyCounts(_ weeks: Int) -> [Int] {
        let cal = Calendar.mondayFirst
        let thisWeek = cal.startOfWeek(.now)
        var counts = Array(repeating: 0, count: weeks)
        for w in finished {
            let ws = cal.startOfWeek(w.start)
            guard let diff = cal.dateComponents([.weekOfYear], from: ws, to: thisWeek).weekOfYear else { continue }
            if diff >= 0, diff < weeks { counts[weeks - 1 - diff] += 1 }
        }
        return counts
    }

    // MARK: Exercises

    func usageCount(_ name: String) -> Int { stats.usage[name.lowercased()]?.count ?? 0 }

    func lastDone(_ name: String) -> Date? { stats.usage[name.lowercased()]?.last }

    /// Built-in, custom and any name found in history, most used first.
    var allExercises: [ExerciseInfo] {
        var seen = Set<String>()
        var list: [ExerciseInfo] = []
        for e in customExercises + Library.builtIn where seen.insert(e.id).inserted { list.append(e) }
        for (key, u) in stats.usage where seen.insert(key).inserted {
            list.append(ExerciseInfo(name: u.name))
        }
        let usage = stats.usage
        return list.sorted { a, b in
            let ca = usage[a.id]?.count ?? 0, cb = usage[b.id]?.count ?? 0
            if ca != cb { return ca > cb }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    func info(_ name: String) -> ExerciseInfo? {
        let key = name.lowercased()
        return customExercises.first { $0.id == key } ?? Library.byKey[key]
    }

    func addCustomExercise(_ e: ExerciseInfo) {
        guard info(e.name) == nil else { return }
        customExercises.append(e)
    }

    /// Exercise names that appear in history, most used first.
    var trainedExercises: [String] {
        stats.usage.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.last > $1.last }
            .map(\.name)
    }

    /// Every time the exercise was done, oldest first.
    func sessions(_ name: String) -> [ExerciseSession] {
        finished.sorted { $0.start < $1.start }.compactMap { w in
            let sets = w.exercises
                .filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
                .flatMap { $0.sets.filter(\.done) }
            return sets.isEmpty ? nil : ExerciseSession(workoutID: w.id, date: w.start, sets: sets)
        }
    }

    // MARK: History mutations

    func deleteWorkout(_ id: UUID) {
        finished.removeAll { $0.id == id }
    }

    func updateFinished(_ w: Workout) {
        guard let i = finished.firstIndex(where: { $0.id == w.id }) else { return }
        finished[i] = w
    }

    @discardableResult
    func saveTemplate(from w: Workout) -> Template {
        var name = w.name
        if templates.contains(where: { $0.name == name }) {
            var n = 2
            while templates.contains(where: { $0.name == "\(w.name) \(n)" }) { n += 1 }
            name = "\(w.name) \(n)"
        }
        let t = Template(name: name, items: w.exercises.map { TemplateItem(exerciseName: $0.name, sets: max(1, $0.sets.count)) })
        templates.append(t)
        return t
    }

    func upsertTemplate(_ t: Template) {
        if let i = templates.firstIndex(where: { $0.id == t.id }) { templates[i] = t } else { templates.append(t) }
    }

    // MARK: Demo data

    #if DEBUG
    /// About 18 finished workouts over six weeks, Push / Pull / Leg rotating, weights creeping up.
    func seed() {
        typealias Spec = (name: String, weights: [Double], reps: [Int])
        let push: [Spec] = [
            ("Bench press", [70, 72.5, 72.5, 75, 75, 77.5], [8, 8, 7]),
            ("Overhead press", [42.5, 42.5, 45, 45, 45, 47.5], [6, 6, 5]),
            ("Incline dumbbell press", [24, 24, 26, 26, 28, 28], [10, 9, 8]),
            ("Tricep pushdown", [25, 27.5, 27.5, 30, 30, 30], [12, 12, 10]),
        ]
        let pull: [Spec] = [
            ("Deadlift", [120, 125, 125, 130, 135, 135], [5, 5, 5]),
            ("Barbell row", [60, 60, 62.5, 62.5, 65, 65], [8, 8, 8]),
            ("Pull-up", [0, 0, 0, 0, 0, 0], []),
            ("Lat pulldown", [55, 55, 57.5, 57.5, 60, 60], [10, 10, 9]),
            ("Bicep curl", [12, 12, 14, 14, 14, 16], [10, 10, 8]),
        ]
        let legs: [Spec] = [
            ("Squat", [95, 97.5, 100, 100, 102.5, 105], [5, 5, 5]),
            ("Romanian deadlift", [80, 80, 85, 85, 87.5, 90], [8, 8, 8]),
            ("Leg press", [140, 150, 150, 160, 160, 170], [10, 10, 10]),
            ("Calf raise", [60, 60, 65, 65, 70, 70], [12, 12, 10]),
        ]
        let pullUpReps = [6, 7, 7, 8, 9, 10]
        let days = ["Push day", "Pull day", "Leg day"]
        let plans = [push, pull, legs]
        let offsets = [39, 37, 35, 32, 30, 28, 25, 23, 21, 18, 16, 14, 11, 9, 7, 4, 2, 0]

        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var out: [Workout] = []
        for (i, off) in offsets.enumerated() {
            let kind = i % 3, cycle = i / 3
            let minutes = Double(46 + (i * 7) % 18)
            let start: Date = off == 0
                ? Date.now.addingTimeInterval(-(minutes + 20) * 60)
                : cal.date(byAdding: .day, value: -off, to: today)!
                    .addingTimeInterval(Double(17 * 3600 + ((i * 13) % 50) * 60))
            var w = Workout(name: days[kind], start: start, end: start.addingTimeInterval(minutes * 60))
            for spec in plans[kind] {
                var sets: [SetEntry]
                if spec.name == "Pull-up" {
                    let r = pullUpReps[cycle]
                    sets = [r, r, r - 1].map { SetEntry(weightKg: nil, reps: $0, done: true) }
                } else {
                    sets = spec.reps.map { SetEntry(weightKg: spec.weights[cycle], reps: $0, done: true) }
                }
                if cycle % 2 == 1 { sets[sets.count - 1].rpe = 8.5 } else if cycle > 0 { sets[sets.count - 1].rpe = 8 }
                var ex = ExerciseEntry(name: spec.name, sets: sets)
                if spec.name == "Squat", cycle >= 3 { ex.note = "Belt on the top set" }
                if spec.name == "Bench press", cycle == 5 { ex.note = "Paused first rep" }
                w.exercises.append(ex)
            }
            out.append(w)
        }
        finished = out
        templates = zip(days, plans).map { name, plan in
            Template(name: name, items: plan.map { TemplateItem(exerciseName: $0.name, sets: 3) })
        }
        customExercises = []
        active = nil
        settings = Settings()
    }

    /// Gives an exercise with no history three earlier sessions (in the three latest workouts),
    /// so a -demoExercise screenshot shows last time's ghost. Values suit its log type.
    func seedDemoHistory(_ name: String) {
        guard sessions(name).isEmpty, let info = info(name) else { return }
        let latest = finished.indices.sorted { finished[$0].start > finished[$1].start }.prefix(3)
        for (age, i) in latest.enumerated() {
            let sets: [SetEntry]
            switch info.type {
            case .weightReps:
                let kg: Double = info.equipment == .kettlebell ? [20, 16, 16][age] : [20, 17.5, 15][age]
                sets = [10, 10, 8].map { SetEntry(weightKg: kg, reps: $0, done: true) }
            case .weightedBodyweight:
                let kg: Double = [15, 10, 10][age]
                sets = [8, 8, 6].map { SetEntry(weightKg: kg, reps: $0, done: true) }
            case .assistedBodyweight:
                let kg: Double = [35, 40, 40][age]
                sets = [8, 8, 7].map { SetEntry(weightKg: kg, reps: $0, done: true) }
            case .reps:
                let r = [10, 9, 8][age]
                sets = [r, r, r - 1].map { SetEntry(reps: $0, done: true) }
            case .duration:
                let t = [75, 70, 60][age]
                sets = [t, t - 5, t - 15].map { SetEntry(seconds: $0, done: true) }
            case .distanceDuration:
                let m: Double = [5000, 4800, 4500][age]
                sets = (0..<3).map { _ in SetEntry(seconds: Int(m * 0.34), distanceM: m, done: true) }
            }
            finished[i].exercises.append(ExerciseEntry(name: info.name, sets: sets))
        }
    }

    /// -tab workout|dashboard|history|progress, -appearance light|dark, -name <text>, -goal 1…7,
    /// and -demoLogged / -demoRest / -demoPad (which need a workout in progress).
    func demoArguments(_ args: [String]) {
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if let t = value("-tab").flatMap(AppTab.init(rawValue:)) { tab = t }
        if let a = value("-appearance").flatMap(Appearance.init(rawValue:)) { settings.appearance = a }
        if let n = value("-name") { settings.name = n }
        if let g = value("-goal").flatMap(Int.init), (1...7).contains(g) { settings.weeklyGoal = g }
        let wantsLive = ["-demoLogged", "-demoRest", "-demoPad", "-demoAllDone", "-demoEndSheet", "-demoEditSet"].contains { args.contains($0) }
        if wantsLive, active == nil {
            var w = Workout(name: "Leg day", start: .now.addingTimeInterval(-14 * 60))
            w.exercises = ["Squat", "Romanian deadlift", "Calf raise"].map {
                ExerciseEntry(name: $0, sets: (0..<3).map { _ in SetEntry() })
            }
            w.exercises[0].note = "Belt on the top set"
            active = w
            tab = .workout
        }
        demoSummary(args)
    }
    #endif
}
