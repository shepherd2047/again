import SwiftUI

/// Guards End on the live workout. Shows each exercise as done, partly done or not started,
/// says that unlogged sets are left out, and offers Finish and save (or, with nothing logged,
/// End without saving). Discard is quiet text with a second confirmation.
struct EndWorkoutSheet: View {
    let workout: Workout
    let onKeepGoing: () -> Void
    let onFinish: () -> Void
    let onDiscard: () -> Void
    @State private var confirmDiscard = false
    /// Set by the first choice (Keep going, Finish, End without saving, Discard). From then on the
    /// sheet is on its way out: further taps are ignored, so a double tap can't fire a second action.
    @State private var chosen = false

    private static let rowHeight: CGFloat = 44

    var body: some View {
        let logged = workout.loggedSetCount
        let planned = workout.plannedSetCount
        let unlogged = planned - logged
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("End workout?")
                    .font(.display(30, .bold))
                    .tracking(-0.9)
                    .foregroundStyle(Color.tallyInk)
                    .accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: workout.start, by: 30)) { ctx in
                    Text("\(Fmt.duration(ctx.date.timeIntervalSince(workout.start))) · \(logged) of \(planned) sets logged")
                        .font(.text(14))
                        .foregroundStyle(Color.tallyMuted)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(workout.exercises) { e in row(e) }
                }
                .padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: Self.rowHeight * CGFloat(min(workout.exercises.count, 6)) + 12)
            .well(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 16)

            Text(footnote(logged: logged, unlogged: unlogged))
                .font(.text(13))
                .lineSpacing(2)
                .foregroundStyle(Color.tallyMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 12)

            Spacer(minLength: 16)

            if logged > 0 {
                Button { if !chosen { confirmDiscard = true } } label: {
                    Text("Discard workout…")
                        .font(.text(14, .medium))
                        .foregroundStyle(Color.tallyMuted)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)
            }

            HStack(spacing: 10) {
                Button { choose(onKeepGoing) } label: {
                    Text("Keep going")
                        .font(.text(15, .semibold))
                        .foregroundStyle(Color.tallyInk)
                        .frame(width: 124, height: 62)
                        .raised(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                if logged > 0 {
                    BigButton(title: "Finish and save") { choose(onFinish) }
                } else {
                    BigButton(title: "End without saving") { choose(onDiscard) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .allowsHitTesting(!chosen)
        .interactiveDismissDisabled(chosen)
        .presentationDetents([.height(detentHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground { DialBackground() }
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { choose(onDiscard) }
        } message: {
            Text("Everything logged in this workout will be lost.")
        }
    }

    /// Runs the first choice only.
    private func choose(_ action: () -> Void) {
        guard !chosen else { return }
        chosen = true
        action()
    }

    /// Title, rows (up to six before the list scrolls), footnote and the buttons.
    private var detentHeight: CGFloat {
        let rows = CGFloat(min(max(workout.exercises.count, 1), 6))
        return 330 + rows * Self.rowHeight
    }

    private func row(_ e: ExerciseEntry) -> some View {
        let done = e.sets.filter(\.done).count
        let total = e.sets.count
        let status: Text = if total == 0 {
            Text("no sets")
        } else if done == total {
            Text("\(done) of \(total) ✓").foregroundStyle(Color.tallyInk)
        } else if done > 0 {
            Text("\(done) of \(total)")
        } else {
            Text("not started")
        }
        return HStack(spacing: 12) {
            Text(e.name)
                .font(.text(15, .semibold))
                .foregroundStyle(Color.tallyInk)
                .lineLimit(1)
            Spacer(minLength: 8)
            status
                .font(.text(14).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: Self.rowHeight)
        .padding(.horizontal, 18)
        .accessibilityElement(children: .combine)
    }

    private func footnote(logged: Int, unlogged: Int) -> String {
        if logged == 0 { return "Nothing is logged yet, so there is nothing to save." }
        if unlogged == 0 { return "Every set is logged and will be saved." }
        let sets = unlogged == 1 ? "The 1 unlogged set is" : "The \(unlogged) unlogged sets are"
        return "\(sets) left out. Everything you logged is saved."
    }
}
