import Foundation

/// A finished workout being edited (H09): a copy with the same id. Nothing is stored until Save hands
/// `result` to `Store.saveEdited`. Values the owner didn't touch stay exactly as they were
/// (docs/data-rules.md, rule 5): sets change only through `SetDraft`, which writes changed fields.
struct WorkoutEdit: Equatable {
    let original: Workout
    var workout: Workout
    /// Sets added inline: their values when added, to tell an untouched one.
    private(set) var added: [UUID: Added] = [:]

    struct Added: Equatable {
        var values: StoredValues
        var type: LogType
    }

    /// One set taken out, with what it takes to put just that set back.
    struct Removed: Equatable {
        var set: SetEntry
        var setIndex: Int
        var exercise: ExerciseEntry
        var exerciseIndex: Int
        /// "Set removed", or what went with it.
        var message: String
    }

    init(_ w: Workout) {
        original = w
        workout = w
    }

    var trimmedName: String { workout.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isChanged: Bool { workout != original }
    var hasSets: Bool { workout.exercises.contains { !$0.sets.isEmpty } }
    var canSave: Bool {
        !trimmedName.isEmpty && !result.exercises.isEmpty && !incomplete.contains { !$0.untouched }
    }

    /// Sets added inline that lack a value they need.
    var incomplete: [(id: UUID, untouched: Bool)] {
        workout.exercises.flatMap(\.sets).compactMap { s in
            guard let a = added[s.id] else { return nil }
            var toDo = s
            toDo.done = false
            guard SetDraft(toDo, type: a.type, unit: .kg).problem != nil else { return nil }
            return (s.id, StoredValues(s) == a.values)
        }
    }

    /// What is stored: the same id, the name trimmed, and no exercise without sets.
    var result: Workout {
        var w = workout
        if w.name != original.name { w.name = trimmedName }
        // An added set left without its values was never a set (data rule 10).
        let blank = Set(incomplete.filter(\.untouched).map(\.id))
        for i in w.exercises.indices { w.exercises[i].sets.removeAll { blank.contains($0.id) } }
        w.exercises.removeAll { $0.sets.isEmpty }
        return w
    }

    func set(_ exID: UUID, _ setID: UUID) -> SetEntry? {
        workout.exercises.first { $0.id == exID }?.sets.first { $0.id == setID }
    }

    /// Values for a new set: those of the set above it, still to be confirmed.
    func newSet(in exID: UUID) -> SetEntry {
        let last = workout.exercises.first { $0.id == exID }?.sets.last
        return SetEntry(weightKg: last?.weightKg, reps: last?.reps, seconds: last?.seconds, distanceM: last?.distanceM)
    }

    mutating func apply(_ d: SetDraft, to setID: UUID, in exID: UUID) {
        guard let i = index(exID), let j = workout.exercises[i].sets.firstIndex(where: { $0.id == setID }) else { return }
        d.apply(to: &workout.exercises[i].sets[j])
    }

    mutating func add(_ d: SetDraft, as new: SetEntry, in exID: UUID) {
        guard let i = index(exID) else { return }
        var s = new
        d.apply(to: &s)
        s.done = true
        workout.exercises[i].sets.append(s)
    }

    /// "+ Add set" with the panel in the list: the set is in the draft at once, logged, with the
    /// values of the set above. Only the page's Save stores it.
    mutating func addSet(in exID: UUID, type: LogType) -> SetRef? {
        guard let i = index(exID) else { return nil }
        var s = newSet(in: exID)
        s.done = true
        workout.exercises[i].sets.append(s)
        added[s.id] = Added(values: StoredValues(s), type: type)
        return SetRef(exID: exID, setID: s.id)
    }

    mutating func add(exercises names: [String]) {
        workout.exercises += names.map { ExerciseEntry(name: $0) }
    }

    /// Takes one set out, and its exercise when that was the last one.
    mutating func remove(_ setID: UUID, in exID: UUID) -> Removed? {
        guard let i = index(exID), let j = workout.exercises[i].sets.firstIndex(where: { $0.id == setID }) else { return nil }
        let e = workout.exercises[i]
        workout.exercises[i].sets.remove(at: j)
        let gone = workout.exercises[i].sets.isEmpty
        if gone { workout.exercises.remove(at: i) }
        return Removed(set: e.sets[j], setIndex: j, exercise: e, exerciseIndex: i,
                       message: !hasSets ? "Last set removed" : gone ? "\(e.name) removed" : "Set removed")
    }

    /// Puts that set back and leaves every other change alone.
    mutating func restore(_ r: Removed) {
        if let i = index(r.exercise.id) {
            workout.exercises[i].sets.insert(r.set, at: min(r.setIndex, workout.exercises[i].sets.count))
        } else {
            var e = r.exercise
            e.sets = [r.set]
            workout.exercises.insert(e, at: min(r.exerciseIndex, workout.exercises.count))
        }
    }

    private func index(_ exID: UUID) -> Int? { workout.exercises.firstIndex { $0.id == exID } }
}

/// When a workout was. It belongs to the day it started, also when it ends after midnight.
struct WorkoutTimes: Equatable {
    var start: Date
    /// Nil for old workouts without one; editing something else never makes one up.
    var end: Date?

    /// An end before the start is an error, never quietly read as the next day.
    var endsTooEarly: Bool { end.map { $0 <= start } ?? false }

    /// What is wrong, in words; nil when it can be saved. A finished workout can't lie in the future.
    func problem(now: Date = .now) -> String? {
        if endsTooEarly { return "End must be after start." }
        if start > now { return "Start can’t be in the future." }
        return (end ?? start) > now ? "End can’t be in the future." : nil
    }
    var duration: TimeInterval? { end.flatMap { $0 > start ? $0.timeIntervalSince(start) : nil } }

    func crossesDays(_ cal: Calendar = .current) -> Bool {
        end.map { !cal.isDate($0, inSameDayAs: start) } ?? false
    }

    /// Another day at the same times.
    mutating func move(to day: Date, _ cal: Calendar = .current) {
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: day)).day ?? 0
        guard days != 0 else { return }
        start = cal.date(byAdding: .day, value: days, to: start) ?? start
        end = end.flatMap { cal.date(byAdding: .day, value: days, to: $0) }
    }
}
