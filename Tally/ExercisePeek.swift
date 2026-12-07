import SwiftUI

/// A read-only look at one exercise of the live workout, shown when a rail card is held
/// (the context-menu preview). It changes nothing: the current exercise, the set being entered,
/// the rest timer and the workout clock carry on underneath, and letting go returns to exactly
/// where you were. "Switch to this" in the menu below it is the way to actually move.
struct ExercisePeek: View {
    let exercise: ExerciseEntry
    let store: Store
    /// "Current", "Next" or nil.
    let role: String?

    var body: some View {
        let type = store.logType(exercise.name)
        let unit = store.settings.unit
        let done = exercise.sets.filter(\.done).count
        let last = store.lastSets(for: exercise.name).filter(\.done)
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(exercise.name)
                    .font(.display(26, .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Color.tallyInk)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text("\(done) of \(exercise.sets.count) sets done")
                        .monospacedDigit()
                        .foregroundStyle(Color.tallyMuted)
                    if let role {
                        Text("·").foregroundStyle(Color.tallyMuted)
                        Text(role).foregroundStyle(Color.tallyInk)
                    }
                }
                .font(.text(14, .semibold))
            }

            if store.rest.isActive { restLine }

            VStack(spacing: 0) {
                ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { i, s in
                    setRow(i, s, type: type, unit: unit)
                    if i < exercise.sets.count - 1 {
                        Rectangle().fill(Color.tallyHairline).frame(height: 1)
                    }
                }
                if exercise.sets.isEmpty {
                    Text("No sets planned")
                        .font(.text(15))
                        .foregroundStyle(Color.tallyMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .well(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Last time")
                Text(last.isEmpty ? "First time" : last.map { pretty(Lift.text($0, type, unit, compact: true)) }.joined(separator: "   "))
                    .font(.text(15, .medium).monospacedDigit())
                    .foregroundStyle(last.isEmpty ? Color.tallyMuted : Color.tallyInk)
                    .lineLimit(2)
            }

            if !exercise.note.isEmpty {
                Text(exercise.note)
                    .font(.text(15))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(3)
            }
        }
        .padding(22)
        .frame(width: 330, alignment: .leading)
        .background { DialBackground() }
    }

    /// One planned or logged set. Planned values come from the same suggestion the hero uses.
    private func setRow(_ i: Int, _ s: SetEntry, type: LogType, unit: WeightUnit) -> some View {
        var shown = s
        if !s.done {
            let sug = store.suggestion(exercise.id, index: i)
            if shown.weightKg == nil { shown.weightKg = sug.weightKg }
            if shown.reps == nil { shown.reps = sug.reps }
            if shown.seconds == nil { shown.seconds = sug.seconds }
            if shown.distanceM == nil { shown.distanceM = sug.distanceM }
        }
        let hasValue = shown.reps != nil || shown.seconds != nil || shown.distanceM != nil || shown.weightKg != nil
        return HStack(spacing: 12) {
            Text("Set \(i + 1)")
                .font(.text(14, .medium))
                .foregroundStyle(Color.tallyMuted)
                .frame(width: 52, alignment: .leading)
            Text(hasValue ? pretty(Lift.text(shown, type, unit, compact: true)) : "–")
                .font(.text(16, s.done ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(s.done ? Color.tallyInk : Color.tallyMuted)
            Spacer(minLength: 0)
            if s.done {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.tallyTick)
            }
        }
        .frame(height: 42)
    }

    /// While resting, the countdown stays in view on top of the peek.
    private var restLine: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("REST")
                    .font(.text(12, .bold))
                    .tracking(1)
                    .foregroundStyle(Color.tallyAccent)
                Text(Fmt.clock(store.rest.remaining(at: ctx.date).rounded(.up)))
                    .font(.text(17, .semibold).monospacedDigit())
                    .foregroundStyle(Color.tallyInk)
                if store.rest.isPaused {
                    Text("paused").font(.text(14)).foregroundStyle(Color.tallyMuted)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .well(Capsule())
    }

    private func pretty(_ s: String) -> String { s.replacingOccurrences(of: "×", with: " × ") }
}
