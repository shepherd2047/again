import Foundation

/// Changes to finished workouts and the owner's exercises. Each is on disk before the screen shows
/// it; false means nothing changed: the write failed, or what it relies on no longer holds.
extension Store {
    /// Replaces the workout with this id. Order, statistics and records follow from `finished`.
    func saveEdited(_ w: Workout) async -> Bool {
        await changeFinished(when: { self.workout(w.id) != nil }) { all in
            if let i = all.firstIndex(where: { $0.id == w.id }) { all[i] = w }
        }
    }

    func removeWorkout(_ id: UUID) async -> Bool {
        await changeFinished { $0.removeAll { $0.id == id } }
    }

    /// Saves the logged sets as a new template. Nil when it could not be written.
    func addTemplate(from w: Workout) async -> Template? {
        let t = templateCopy(of: w)
        return await saveTemplate(t, isNew: true) ? t : nil
    }

    /// The built-in or own exercise that already has this name or alias, ignoring case and spaces (A09).
    /// A name known only from past workouts is free: creating it gives that history its type and body part.
    func existingExercise(_ name: String) -> ExerciseInfo? {
        let k = Self.nameKey(name)
        guard !k.isEmpty else { return nil }
        let all = customExercises + Library.builtIn
        return all.first { Self.nameKey($0.name) == k }
            ?? all.first { ($0.aliases ?? []).contains { Self.nameKey($0) == k } }
    }

    nonisolated static func nameKey(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace }
    }

    /// Adds an exercise of the owner's. False when the name is empty or taken, or the write failed.
    func createExercise(_ e: ExerciseInfo) async -> Bool {
        var e = e
        e.name = e.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.name.isEmpty, existingExercise(e.name) == nil else { return false }
        // Spaced differently in past workouts: their spelling, or the history would stay another exercise.
        let k = Self.nameKey(e.name)
        if stats.usage[e.id] == nil, let known = stats.usage.values.first(where: { Self.nameKey($0.name) == k }) { e.name = known.name }
        let new = e
        // Asked again: another new exercise may be on its way to the disk.
        return await changeCustomExercises(when: { self.existingExercise(new.name) == nil }) { $0.append(new) }
    }

    /// "Last time", the one definition for the live workout, the summary, History and the editor: the
    /// logged sets of this exercise in the latest workout that counts before this one (never a later
    /// one), following the setting. An exercise listed twice in that workout is one, in the order logged.
    func earlierSets(_ name: String, before w: Workout) -> [SetEntry] {
        guard let sessions = records.records(exerciseKey(name))?.sessions else { return [] }
        let match = sessions.last { s in
            guard s.date < w.start, s.workoutID != w.id else { return false }
            guard settings.lastTime == .sameName else { return true }
            return s.workoutName.caseInsensitiveCompare(w.name) == .orderedSame
        }
        return match?.sets ?? []
    }
}

extension Workout {
    /// Nil without an end, or with one that makes no sense: a missing length is not 0 min.
    var length: TimeInterval? { WorkoutTimes(start: start, end: end).duration }

    /// "Tue, Dec 15 · 7:10 AM   ·   28 min   ·   5 sets", leaving out what isn't known.
    func facts(sets: Bool = true) -> String {
        let day = start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return ["\(day) · \(start.formatted(date: .omitted, time: .shortened))",
                length.map(Fmt.duration), sets ? TemplateItemRow.sets(doneSetCount) : nil]
            .compactMap { $0 }.joined(separator: "\u{2003}·\u{2003}")
    }
}

/// The finished workouts by the day they started, newest first. Rebuilt only when history or the
/// time zone changes (docs/data-rules.md, rule 8).
@MainActor
final class HistoryDays {
    struct Day: Identifiable {
        var id: Date
        var workouts: [Workout]
    }

    private(set) var days: [Day] = []
    private(set) var byDay: [Date: [Workout]] = [:]
    private var key = ""

    func update(_ store: Store) {
        let all = store.finished  // registers observation even when nothing is rebuilt
        let k = "\(store.historyVersion)|\(all.count)|\(TimeZone.current.identifier)"
        guard k != key else { return }
        key = k
        byDay = Self.group(all)
        days = byDay.map { Day(id: $0.key, workouts: $0.value) }.sorted { $0.id > $1.id }
    }

    nonisolated static func group(_ all: [Workout], _ cal: Calendar = .current) -> [Date: [Workout]] {
        Dictionary(grouping: all.sorted { $0.start > $1.start }) { cal.startOfDay(for: $0.start) }
    }
}
