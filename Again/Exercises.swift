import Foundation

/// The owner's own exercises: whose names mean which, and what may be done with them.
struct Renamed: Equatable {
    /// The old `ExerciseKey`, and the new name.
    var from: String
    var to: String
    var number: Int
}

extension Store {
    nonisolated static func ownNames(one name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    nonisolated static func ownNames(_ all: [ExerciseInfo]) -> Set<String> {
        Set(all.map { ownNames(one: $0.name) })
    }

    /// The owner's exercise of this name, ignoring capitals and outer spaces. Never a built-in one.
    func ownExercise(_ name: String) -> ExerciseInfo? {
        let n = Self.ownNames(one: name)
        return customExercises.first { Self.ownNames(one: $0.name) == n }
    }

    /// Whether a name written in a workout or template means the owner's exercise `own`.
    nonisolated static func means(_ own: String, _ custom: [ExerciseInfo]) -> (String) -> Bool {
        let names = ownNames(custom), key = ownNames(one: own)
        return { ExerciseKey.of($0, custom: names) == key }
    }

    /// Exercise names in entries the app can't read, as far as they can be made out.
    nonisolated static func damagedNames(_ d: Damaged) -> [String] {
        func list(_ v: JSONValue?, _ key: String, _ name: String) -> [String] {
            guard case .object(let o)? = v, case .array(let all)? = o[key] else { return [] }
            return all.compactMap {
                guard case .object(let e) = $0, case .string(let s)? = e[name] else { return nil }
                return s
            }
        }
        return (d.workouts + [d.live].compactMap { $0 }).flatMap { list($0, "exercises", "name") }
            + d.templates.flatMap { list($0, "items", "exerciseName") }
    }

    /// Every exercise name written in workouts, the live one, templates and damaged entries.
    nonisolated static func references(_ s: Snapshot) -> [String] {
        var out: [String] = []
        for w in s.finished { out += w.exercises.map(\.name) }
        out += s.active?.exercises.map(\.name) ?? []
        for t in s.templates { out += t.items.map(\.exerciseName) }
        return out + damagedNames(s.damaged)
    }

    nonisolated static func isUsed(_ own: String, in s: Snapshot) -> Bool {
        references(s).contains(where: means(own, s.customExercises))
    }

    /// The new name in the exercise and in every reference to it. Nothing else changes.
    nonisolated static func rename(_ s: inout Snapshot, _ old: String, to new: String) {
        let mine = means(old, s.customExercises)
        for w in s.finished.indices {
            for e in s.finished[w].exercises.indices where mine(s.finished[w].exercises[e].name) {
                s.finished[w].exercises[e].name = new
            }
        }
        if var live = s.active {
            for e in live.exercises.indices where mine(live.exercises[e].name) { live.exercises[e].name = new }
            s.active = live
        }
        for t in s.templates.indices {
            for i in s.templates[t].items.indices where mine(s.templates[t].items[i].exerciseName) {
                s.templates[t].items[i].exerciseName = new
            }
        }
        for i in s.customExercises.indices where ownNames(one: s.customExercises[i].name) == ownNames(one: old) {
            s.customExercises[i].rename(to: new)
        }
    }

    /// Hidden when used anywhere, else gone.
    nonisolated static func remove(_ s: inout Snapshot, _ name: String) {
        let used = isUsed(name, in: s), n = ownNames(one: name)
        if used {
            for i in s.customExercises.indices where ownNames(one: s.customExercises[i].name) == n {
                s.customExercises[i].setHidden(true)
            }
        } else {
            s.customExercises.removeAll { ownNames(one: $0.name) == n }
        }
    }

    // MARK: Renaming

    /// The names, spaces and capitals aside, that stand for something other than the exercise `name`.
    /// Goes through all of history: once per question, not per drawing.
    func namesInUse(besides name: String) -> Set<String> {
        let mine = Self.means(name, customExercises)
        return Set(Self.references(snapshot).filter { !mine($0) }.map(Self.nameKey))
    }

    /// Why the own exercise `old` can't be called `new`; nil when it can. `used` is `namesInUse`.
    func renameProblem(_ old: String, to new: String, used: Set<String>) -> String? {
        let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
        let k = Self.nameKey(new)
        guard !k.isEmpty else { return "Enter a name." }
        let mine = Self.ownNames(one: old)
        // Other capitals are the same exercise by every comparison: nothing can be taken or merged.
        if Self.ownNames(one: new) == mine { return nil }
        let others = customExercises.filter { Self.ownNames(one: $0.name) != mine }
        // Its own name in other capitals or spacing may shadow a built-in alias, as it does already.
        let all = Self.nameKey(old) == k ? others : others + Library.builtIn
        let taken = all.first { Self.nameKey($0.name) == k }
            ?? all.first { ($0.aliases ?? []).contains { Self.nameKey($0) == k } }
        if let taken {
            if taken.isHidden { return Self.removedMessage(taken.name) }
            return Self.nameKey(taken.name) == k ? "\(taken.name) already exists." : "\(new) already exists as \(taken.name)."
        }
        // Two histories put together can't be taken apart again.
        let damaged = damaged.exercises.contains {
            guard case .object(let o) = $0, case .string(let s)? = o["name"] else { return false }
            return Self.nameKey(s) == k
        }
        if used.contains(k) || damaged { return "\(new) is already used for something else." }
        return nil
    }

    nonisolated static func removedMessage(_ name: String) -> String {
        "You removed \(name). Bring it back in Settings, Your exercises."
    }

    // MARK: Counts

    /// The number of finished workouts each own exercise is in, by its name as `ownNames` gives it.
    nonisolated static func uses(_ finished: [Workout], _ custom: [ExerciseInfo]) -> [String: Int] {
        let names = ownNames(custom)
        var out: [String: Int] = [:]
        for w in finished {
            for k in Set(w.exercises.map { ExerciseKey.of($0.name, custom: names) }) where names.contains(k) {
                out[k, default: 0] += 1
            }
        }
        return out
    }

    /// Keys of the removed exercises: offered nowhere.
    var hiddenKeys: Set<String> {
        let all = customExercises.filter(\.isHidden)
        guard !all.isEmpty else { return [] }
        let key = Self.exerciseKeys(customExercises)
        return Set(all.map { key($0.name) })
    }
}
