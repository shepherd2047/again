import Foundation

/// How long to rest after the sets of one exercise: every set the same, remembered for later workouts.
/// Kept in UserDefaults like the bar chosen (`BarChoice`), never in the workout file.
enum RestLength {
    static let betweenExercises = 180
    static let choices = [60, 90, 120, 180, 300]

    static func key(_ exercise: String) -> String { "restSeconds.\(exercise)" }

    static func chosen(_ exercise: String, in defaults: UserDefaults) -> Int? {
        let s = defaults.integer(forKey: key(exercise))
        return s > 0 ? s : nil
    }

    static func store(_ seconds: Int, _ exercise: String, in defaults: UserDefaults) {
        defaults.set(seconds, forKey: key(exercise))
    }

    /// Where a catalogue exercise starts before anything is chosen. Nil: nothing to go by (cardio,
    /// "Other"), so the rest length in Settings.
    static func start(_ e: ExerciseInfo) -> Int? {
        if e.bodyPart == .cardio || e.bodyPart == .other { return nil }
        if e.bodyPart == .core || e.equipment == .bodyweight { return 60 }
        let name = e.name.lowercased()
        let oneJoint = ["curl", "raise", " fly", "extension", "pushdown", "kickback", "shrug", "abduction", "adduction",
                        "pec deck", "crossover", "pull-apart", "face pull", "straight-arm", "skull crusher", "pinch"]
        if oneJoint.contains(where: name.contains) { return 90 }
        let bigLifts = ["squat", "deadlift", "rack pull", "bench press", "floor press", "overhead press",
                        "barbell press", "push press", "behind-the-neck press", " row"]
        if e.equipment == .barbell || e.equipment == .trapBar, !name.contains("upright"),
           bigLifts.contains(where: name.contains) { return 180 }
        return 120
    }
}

/// The real rest between two sets, from when each was logged.
enum RealRest {
    static func seconds(_ before: SetEntry, _ after: SetEntry) -> Int? {
        guard before.done, after.done, let a = before.loggedAt, let b = after.loggedAt else { return nil }
        let s = b.timeIntervalSince(a)
        return s >= 5 && s <= 30 * 60 ? Int(s.rounded()) : nil
    }
}
