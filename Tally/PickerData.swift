import Foundation

/// One exercise as done in a recent session (done sets only).
struct RecentExercise: Identifiable {
    var id: String { name.lowercased() }
    var name: String
    var sets: [SetEntry]
}

/// A recent finished workout as the add-exercise picker shows it.
struct RecentSession: Identifiable {
    var id: UUID { workout.id }
    var workout: Workout
    var exercises: [RecentExercise]
}

/// Last time an exercise was done: its top set, the date and how many sets.
struct LastPerformance {
    var topSet: SetEntry
    var date: Date
    var setCount: Int
}

/// The best set of a list for this log type, else the last one.
func topSet(_ sets: [SetEntry], _ type: LogType) -> SetEntry? {
    let scored = sets.compactMap { s in Lift.score(s, type).map { (s, $0) } }
    return scored.max(by: { $0.1 < $1.1 })?.0 ?? sets.last
}

extension Store {
    /// Finished workouts from the last ~30 days, newest first, each with its exercises (in session
    /// order) and their done sets. Sample workouts are left out when there are real ones.
    func recentSessions(limit: Int = 6, days: Int = 30) -> [RecentSession] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let hasReal = finished.contains { $0.sample != true }
        var out: [RecentSession] = []
        for w in historyNewestFirst where w.start >= cutoff {
            if hasReal && w.sample == true { continue }
            var seen = Set<String>()
            var list: [RecentExercise] = []
            for e in w.exercises {
                let done = e.sets.filter(\.done)
                guard !done.isEmpty else { continue }
                let key = e.name.lowercased()
                if seen.insert(key).inserted {
                    list.append(RecentExercise(name: e.name, sets: done))
                } else if let i = list.firstIndex(where: { $0.id == key }) {
                    list[i].sets += done
                }
            }
            guard !list.isEmpty else { continue }
            out.append(RecentSession(workout: w, exercises: list))
            if out.count >= limit { break }
        }
        return out
    }

    /// The top set, date and set count of the most recent session that has this exercise.
    func lastPerformance(_ name: String) -> LastPerformance? {
        var best: (Workout, [SetEntry])?
        for w in finished {
            if let b = best, b.0.start >= w.start { continue }
            let sets = w.exercises
                .filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
                .flatMap { $0.sets.filter(\.done) }
            if !sets.isEmpty { best = (w, sets) }
        }
        guard let (w, sets) = best, let top = topSet(sets, logType(name)) else { return nil }
        return LastPerformance(topSet: top, date: w.start, setCount: sets.count)
    }

    /// Exercise count and last trained date per body part (no body part counts as Other).
    func bodyPartSummary() -> [BodyPart: (count: Int, last: Date?)] {
        var out: [BodyPart: (count: Int, last: Date?)] = [:]
        let usage = stats.usage
        for e in allExercises {
            let bp = e.bodyPart ?? .other
            var cur = out[bp] ?? (0, nil)
            cur.count += 1
            if let d = usage[e.id]?.last, d > (cur.last ?? .distantPast) { cur.last = d }
            out[bp] = cur
        }
        return out
    }

    func lastTrained(_ bodyPart: BodyPart) -> Date? { bodyPartSummary()[bodyPart]?.last }

    func count(_ bodyPart: BodyPart) -> Int { bodyPartSummary()[bodyPart]?.count ?? 0 }

    /// Appends every exercise of a past session with the number of sets it had then (empty; the
    /// live screen fills placeholders from last time; exercises with no done set are left out), then `extra` with three sets each.
    /// Exercises already in the workout are skipped. Selects the first one added.
    func addExercises(fromSession w: Workout, extra: [String]) {
        guard active != nil else { return }
        var have = Set(active?.exercises.map { $0.name.lowercased() } ?? [])
        var new: [ExerciseEntry] = []
        func add(_ name: String, _ count: Int) {
            guard have.insert(name.lowercased()).inserted else { return }
            new.append(ExerciseEntry(name: name, sets: (0..<max(1, count)).map { _ in SetEntry() }))
        }
        // Same rule as recentSessions: exercises with at least one done set, counts merged by name.
        var counts: [(String, Int)] = []
        for e in w.exercises {
            let done = e.sets.filter(\.done).count
            guard done > 0 else { continue }
            if let i = counts.firstIndex(where: { $0.0.caseInsensitiveCompare(e.name) == .orderedSame }) {
                counts[i].1 += done
            } else {
                counts.append((e.name, done))
            }
        }
        for (n, c) in counts { add(n, c) }
        for n in extra { add(n, 3) }
        active?.exercises.append(contentsOf: new)
        if let first = new.first { selectedExerciseID = first.id }
    }
}

/// Relative day labels: "Today", "Yesterday", "4 days ago", then "Thu 3 Dec" (or "3 Dec").
enum RelDay {
    static func text(_ d: Date, weekday: Bool = false, now: Date = .now) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<0: break
        case 0: return "Today"
        case 1: return "Yesterday"
        case 2...6: return "\(days) days ago"
        default: break
        }
        return weekday ? d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) : Fmt.dayMonth(d)
    }
}
