import Foundation

/// The edit sheet's data side (WorkoutEditSheet): the text each field starts with, and how the
/// edited text goes back into the workout. Only fields whose text the owner changed are written
/// (docs/data-rules.md, rule 5): the shown text is rounded (two decimals, whole seconds), so
/// writing every field back would quietly round every set of the workout.
enum WorkoutEdit {
    /// Set id -> field -> text in the field.
    typealias Texts = [UUID: [FieldKind: String]]

    /// The text each field shows when the sheet opens.
    static func texts(for w: Workout, unit: WeightUnit) -> Texts {
        var out: Texts = [:]
        for e in w.exercises {
            for s in e.sets {
                out[s.id] = [
                    .weight: s.weightKg.map { Fmt.number(unit.fromKg($0)) } ?? "",
                    .reps: s.reps.map(String.init) ?? "",
                    .seconds: s.seconds.map { Fmt.clock(Double($0)) } ?? "",
                    .distance: s.distanceM.map { Fmt.number(unit.fromMetres($0)) } ?? "",
                ]
            }
        }
        return out
    }

    /// The workout with the edits applied. A field is written only when its text differs from
    /// `original`. A set whose last field (reps or time) the owner cleared is dropped, and so
    /// is an exercise left with no sets. Untouched sets are kept exactly as they were.
    static func apply(_ draft: Workout, edited: Texts, original: Texts, unit: WeightUnit,
                      type: (String) -> LogType) -> Workout {
        var w = draft
        w.name = w.name.trimmingCharacters(in: .whitespaces)
        for i in w.exercises.indices {
            let fields = type(w.exercises[i].name).fields
            var cleared = Set<UUID>()
            for j in w.exercises[i].sets.indices {
                let id = w.exercises[i].sets[j].id
                guard let t = edited[id] else { continue }
                let before = original[id] ?? [:]
                func changed(_ k: FieldKind) -> String? {
                    guard fields.contains(k), let now = t[k], now != (before[k] ?? "") else { return nil }
                    return now
                }
                if let v = changed(.weight) { w.exercises[i].sets[j].weightKg = number(v).map(unit.toKg) }
                if let v = changed(.reps) { w.exercises[i].sets[j].reps = Int(v.trimmingCharacters(in: .whitespaces)) }
                if let v = changed(.seconds) { w.exercises[i].sets[j].seconds = seconds(v) }
                if let v = changed(.distance) { w.exercises[i].sets[j].distanceM = number(v).map(unit.toMetres) }
                if let last = fields.last, [.reps, .seconds].contains(last), changed(last) != nil {
                    let s = w.exercises[i].sets[j]
                    let value = last == .reps ? s.reps : s.seconds
                    if (value ?? 0) == 0 { cleared.insert(id) }
                }
            }
            w.exercises[i].sets.removeAll { cleared.contains($0.id) }
        }
        w.exercises.removeAll { $0.sets.isEmpty }
        return w
    }

    /// "62.5" or "62,5" -> 62.5.
    static func number(_ t: String) -> Double? {
        Double(t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// "1:30" or "90" -> 90 seconds.
    static func seconds(_ t: String) -> Int? {
        let parts = t.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2, let m = parts[0], let s = parts[1] { return m * 60 + s }
        if parts.count == 1, let s = parts[0] { return s }
        return nil
    }
}
