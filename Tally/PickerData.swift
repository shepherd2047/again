import Foundation

/// A recent finished workout as the add-exercise picker shows it.
struct RecentSession: Identifiable {
    var id: UUID { workout.id }
    var workout: Workout
    /// Names of the exercises with a logged set, in workout order, each once.
    var exercises: [String]
}

extension Store {
    /// The latest finished workouts, newest first. Sample workouts are left out when there are real ones.
    func recentSessions(limit: Int = 20) -> [RecentSession] {
        let hasReal = finished.contains { $0.sample != true }
        let key = Self.exerciseKeys(customExercises)
        var out: [RecentSession] = []
        for w in historyNewestFirst where !(hasReal && w.sample == true) {
            var seen = Set<String>()
            let names = w.exercises
                .filter { $0.sets.contains(where: \.done) && seen.insert(key($0.name)).inserted }
                .map(\.name)
            guard !names.isEmpty else { continue }
            out.append(RecentSession(workout: w, exercises: names))
            if out.count == limit { break }
        }
        return out
    }

    /// The exercises done last, latest first, each once.
    func recentExercises(limit: Int = 5) -> [String] {
        let key = Self.exerciseKeys(customExercises)
        var seen = Set<String>()
        return Array(recentSessions().flatMap(\.exercises).filter { seen.insert(key($0)).inserted }.prefix(limit))
    }

    /// The names that are not in `there` yet, an alias or other capitals counting as the same exercise.
    func missing(_ names: [String], from there: [String]) -> [String] {
        let key = Self.exerciseKeys(customExercises)
        let keys = Set(there.map(key))
        return names.filter { !keys.contains(key($0)) }
    }

    /// Exercises that match every word of the search (in the name, an alias or the equipment) and both
    /// filters. Best match first, then the ones done lately, then by name.
    func searchExercises(_ query: String, bodyPart: BodyPart?, equipment: Equipment?) -> [ExerciseInfo] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let whole = words.joined(separator: " ")
        let usage = stats.usage
        func rank(_ e: ExerciseInfo) -> Int {
            let name = e.name.lowercased()
            if name.hasPrefix(whole) { return 0 }
            if name.contains(whole) { return 1 }
            return (e.aliases ?? []).contains { $0.localizedCaseInsensitiveContains(whole) } ? 2 : 3
        }
        return allExercises
            .filter { e in
                (bodyPart == nil || (e.bodyPart ?? .other) == bodyPart)
                    && (equipment == nil || (e.equipment ?? .other) == equipment)
                    && words.allSatisfy { e.matches($0) || (e.equipment?.rawValue.localizedCaseInsensitiveContains($0) ?? false) }
            }
            .map { (e: $0, rank: rank($0), last: usage[$0.id]?.last ?? .distantPast) }
            .sorted { a, b in
                if a.rank != b.rank { return a.rank < b.rank }
                if a.last != b.last { return a.last > b.last }
                return a.e.name.localizedCaseInsensitiveCompare(b.e.name) == .orderedAscending
            }
            .map(\.e)
    }
}

extension LogType {
    /// "Record as" when creating an exercise.
    var title: String {
        switch self {
        case .weightReps: "Weight × reps"
        case .reps: "Reps only"
        case .duration: "Time"
        case .distanceDuration: "Distance + time"
        case .weightedBodyweight: "Added weight × reps"
        case .assistedBodyweight: "Assistance × reps"
        }
    }
}
