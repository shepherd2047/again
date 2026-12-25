import Foundation

/// The one source of personal records (docs/data-rules.md, rule 6), built from the finished
/// workouts, oldest first. The live PR tag, the Summary, History, the records in Progress
/// and the next-set recommendation all read it; nothing else decides what a record is.
///
/// Rules (audit: https://claude.ai/artifact/6BDq8xL9sZz9Jp43Q9rJn9):
/// - Done sets only. Sample workouts count only when there are no real ones.
/// - e1RM: Epley (the weight itself for a single), loaded lifts only, 1–10 reps.
/// - Rep max: `repBest[r]` = heaviest weight lifted for at least r reps (r ≤ 20), loaded lifts.
/// - Other log types: `Lift.score` (most reps, longest, furthest, least assistance).
/// - At most one record per exercise per workout: e1RM, else a rep max, else the best score.
/// - An exercise's first session is its baseline, not a record.
/// - Ties don't count: a weight must beat the old one by 0.01 kg, an e1RM by 0.01%, a score by 1e-6.
struct RecordIndex: Sendable {
    static let maxE1RMReps = 10
    static let maxRepMaxReps = 20

    /// A best value and the set that holds it.
    struct Best: Equatable, Sendable {
        var value: Double
        var set: SetEntry
        var workoutID: UUID
        var date: Date
    }

    enum Kind: Equatable, Sendable {
        case e1RM
        /// Heaviest for at least this many reps.
        case repMax(Int)
        /// Most reps, longest time, furthest, least assistance.
        case best
    }

    /// A record set in one workout.
    struct Event: Equatable, Sendable {
        var kind: Kind
        var key: String
        var name: String
        var set: SetEntry
        var value: Double
        /// What it beat.
        var previous: Best
        var workoutID: UUID
        var date: Date
    }

    /// One exercise in one workout.
    struct SessionFacts: Equatable, Sendable {
        var workoutID: UUID
        var workoutName: String
        var date: Date
        /// Done sets, in the order logged (an exercise added twice is merged).
        var sets: [SetEntry]
        /// Best e1RM over sets of 1–10 reps (nil for other log types or none in range).
        var bestE1RM: Double?
        var topWeightKg: Double?
        var volumeKg: Double
        var bestScore: Double?
    }

    struct ExerciseRecords: Equatable, Sendable {
        var key: String
        /// The name as last written.
        var name: String
        var type: LogType
        /// Oldest first.
        var sessions: [SessionFacts] = []
        var e1RM: Best?
        var repBest: [Int: Best] = [:]
        var best: Best?
    }

    private(set) var byExercise: [String: ExerciseRecords] = [:]
    private(set) var eventsByWorkout: [UUID: [Event]] = [:]
    /// Ids of the workouts that count, newest first.
    private(set) var newestFirst: [UUID] = []

    func records(_ key: String) -> ExerciseRecords? { byExercise[key] }
    func events(_ workoutID: UUID) -> [Event] { eventsByWorkout[workoutID] ?? [] }

    /// - Parameters:
    ///   - type: log type by exercise name.
    ///   - key: identity of an exercise by name (`ExerciseKey`).
    static func build(_ finished: [Workout], type: (String) -> LogType, key: (String) -> String) -> RecordIndex {
        var index = RecordIndex()
        let counted = counted(finished)
        for w in counted {
            for (k, entry) in sessions(of: w, key: key) {
                let t = index.byExercise[k]?.type ?? type(entry.name)
                let prior = index.byExercise[k]
                if let e = evaluate(entry.sets, type: t, prior: prior, workoutID: w.id, date: w.start) {
                    index.eventsByWorkout[w.id, default: []].append(e)
                }
                var r = prior ?? ExerciseRecords(key: k, name: entry.name, type: t)
                r.name = entry.name
                add(entry.sets, type: t, workout: w, to: &r)
                index.byExercise[k] = r
            }
        }
        index.newestFirst = counted.reversed().map(\.id)
        return index
    }

    /// The workouts that records and statistics count, oldest first: all of them, or only the real ones
    /// once there is one. History itself lists every workout.
    static func counted(_ finished: [Workout]) -> [Workout] {
        let hasReal = finished.contains { $0.sample != true }
        return finished
            .filter { !hasReal || $0.sample != true }
            .sorted { $0.start != $1.start ? $0.start < $1.start : $0.id.uuidString < $1.id.uuidString }
    }

    /// Done sets per exercise key in one workout, in the order the exercises first appear.
    static func sessions(of w: Workout, key: (String) -> String) -> [(String, (name: String, sets: [SetEntry]))] {
        var order: [String] = []
        var map: [String: (name: String, sets: [SetEntry])] = [:]
        for e in w.exercises {
            let done = e.sets.filter(\.done)
            guard !done.isEmpty else { continue }
            let k = key(e.name)
            if map[k] == nil { order.append(k); map[k] = (e.name, []) }
            map[k]!.sets += done
        }
        return order.map { ($0, map[$0]!) }
    }

    /// The record these done sets set against `prior` (the exercise's history before this workout),
    /// or nil. The live screen calls this with the sets logged so far, so its tag always matches
    /// what the Summary and History show once the workout is finished.
    static func evaluate(_ sets: [SetEntry], type: LogType, prior: ExerciseRecords?,
                         workoutID: UUID = UUID(), date: Date = .now) -> Event? {
        guard let prior, !prior.sessions.isEmpty else { return nil }
        let done = sets.filter(\.done)
        func event(_ kind: Kind, _ s: SetEntry, _ v: Double, _ prev: Best) -> Event {
            Event(kind: kind, key: prior.key, name: prior.name, set: s, value: v, previous: prev,
                  workoutID: workoutID, date: date)
        }
        if loaded(type) {
            // 1. Estimated max.
            if let prev = prior.e1RM,
               let (s, v) = done.compactMap({ s in e1RM(s).map { (s, $0) } }).max(by: { $0.1 < $1.1 }),
               v > prev.value * (1 + 1e-4) {
                return event(.e1RM, s, v, prev)
            }
            // 2. Heaviest for its reps, the biggest step up wins.
            var bestRep: (Event, Double)?
            for s in done {
                guard let w = s.weightKg, w > 0, let r = s.reps, (1...maxRepMaxReps).contains(r),
                      let prev = prior.repBest[r], w > prev.value + 0.01 else { continue }
                let gain = (w - prev.value) / prev.value
                if gain > bestRep?.1 ?? -1 { bestRep = (event(.repMax(r), s, w, prev), gain) }
            }
            if let bestRep { return bestRep.0 }
            return nil
        }
        // 3. Other log types: the best score.
        guard let prev = prior.best,
              let (s, v) = done.compactMap({ s in Lift.score(s, type).map { (s, $0) } }).max(by: { $0.1 < $1.1 }),
              v > prev.value + 1e-6 else { return nil }
        return event(.best, s, v, prev)
    }

    /// e1RM of a set that counts for it (1–10 reps, weight > 0), else nil.
    static func e1RM(_ s: SetEntry) -> Double? {
        guard let r = s.reps, (1...maxE1RMReps).contains(r), let w = s.weightKg, w > 0 else { return nil }
        return Lift.e1RM(s)
    }

    static func loaded(_ type: LogType) -> Bool { type == .weightReps || type == .weightedBodyweight }

    private static func add(_ sets: [SetEntry], type: LogType, workout: Workout, to r: inout ExerciseRecords) {
        func better(_ old: Best?, _ v: Double, _ s: SetEntry) -> Best? {
            guard v > (old?.value ?? -.infinity) else { return old }
            return Best(value: v, set: s, workoutID: workout.id, date: workout.start)
        }
        var facts = SessionFacts(workoutID: workout.id, workoutName: workout.name, date: workout.start, sets: sets,
                                 bestE1RM: nil, topWeightKg: nil, volumeKg: Lift.volume(sets, type), bestScore: nil)
        for s in sets {
            if let v = Lift.score(s, type) {
                facts.bestScore = max(facts.bestScore ?? v, v)
                r.best = better(r.best, v, s)
            }
            guard loaded(type) else { continue }
            if let w = s.weightKg, w > 0 { facts.topWeightKg = max(facts.topWeightKg ?? w, w) }
            if let v = e1RM(s) {
                facts.bestE1RM = max(facts.bestE1RM ?? v, v)
                r.e1RM = better(r.e1RM, v, s)
            }
            if let w = s.weightKg, w > 0, let reps = s.reps, reps > 0 {
                for n in 1...min(reps, maxRepMaxReps) { r.repBest[n] = better(r.repBest[n], w, s) }
            }
        }
        r.sessions.append(facts)
    }
}

/// Identity of an exercise by name (docs/data-rules.md, rule 7): trimmed and lower-cased, and a
/// built-in alias resolved to its exercise, unless the owner has a custom exercise by that name.
enum ExerciseKey {
    static func of(_ name: String, custom: Set<String> = []) -> String {
        let k = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if custom.contains(k) { return k }
        return Library.byKey[k]?.id ?? k
    }
}
