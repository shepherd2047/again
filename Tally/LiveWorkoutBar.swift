import SwiftUI

/// The live workout, kept in sight on every tab but Workout: a raised bar just above the tab
/// bar with the workout's name and clock, the exercise and set you return to and, while
/// resting, the rest countdown. When rest runs out on another tab the bar says "Rest over"
/// for a minute (the haptic still fires from `RestTimer`, whichever tab is open).
/// Tap it to go back to the workout. It knows nothing about the other tabs, so it works
/// with any number of them.
struct LiveWorkoutBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let w = store.active {
            Button {
                store.tab = .workout
            } label: {
                TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                    content(w, now: ctx.date)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Back to the workout")
        }
    }

    private func content(_ w: Workout, now: Date) -> some View {
        let rest = store.rest
        let resting = rest.isActive
        let restOver = !resting && rest.finishedRecently(at: now)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 12) {
            Circle().fill(Color.tallyAccent).frame(width: 8, height: 8)
                .shadow(color: Color.tallyAccent.opacity(0.5), radius: 4)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(w.name.isEmpty ? "Workout" : w.name)
                        .font(.text(15, .semibold))
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                    Text(Fmt.elapsed(now.timeIntervalSince(w.start)))
                        .font(.text(15).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                        .fixedSize()
                        .accessibilityLabel("elapsed \(Fmt.elapsed(now.timeIntervalSince(w.start)))")
                }
                if let line = detail(w, restOver: restOver) {
                    Text(line)
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if resting {
                let left = Fmt.clock(rest.remaining(at: now))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(rest.isPaused ? "PAUSED" : "REST")
                        .font(.text(11, .bold))
                        .tracking(0.6)
                        .foregroundStyle(Color.tallyAccent)
                    Text(left)
                        .font(.display(22, .bold).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rest.isPaused ? "Rest paused, \(left) left" : "Rest, \(left) left")
            } else if restOver {
                Text("Rest over")
                    .font(.text(14, .bold))
                    .foregroundStyle(Color.tallyAccent)
            }

            Image(systemName: "chevron.up")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.tallyMuted)
                .accessibilityHidden(true)
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
        .frame(height: 58)
        .contentShape(shape)
        .raised(shape)
    }

    /// What you go back to: "Squat · set 3 of 4", or, once the exercise is done, the one the
    /// workout screen calls up next. After rest runs out it reads "Next: Squat, set 3 of 4".
    /// Once every set is logged: "All sets logged · tap to finish".
    private func detail(_ w: Workout, restOver: Bool) -> String? {
        // Every planned set is logged: the workout screen's primary is Finish workout.
        if w.allSetsLogged { return "All sets logged · tap to finish" }
        guard let ex = store.currentExercise(in: w) else { return nil }
        if let i = ex.sets.firstIndex(where: { !$0.done }) {
            let set = "set \(i + 1) of \(ex.sets.count)"
            return restOver ? "Next: \(ex.name), \(set)" : "\(ex.name) · \(set)"
        }
        if let id = store.upNext(after: ex.id, in: w), let next = w.exercises.first(where: { $0.id == id }) {
            return "Next: \(next.name)"
        }
        return "All sets logged"
    }
}
