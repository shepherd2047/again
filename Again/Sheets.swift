import SwiftUI

// MARK: - Finish summary

/// Shown right after a workout is saved (design E07, E08): one comparison with last time where there is
/// a fair one, and what was logged. Done goes back to Train; saving it as a template and discarding
/// it sit behind the dots.
struct SummarySheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @Environment(\.colorScheme) private var scheme
    private enum Panel: String, Identifiable {
        case discard, discardFailed, saveFailed
        var id: String { rawValue }
    }
    @State private var panel: Panel?
    /// Being written: nothing can be tapped, and this page stays until it is on disk.
    @State private var busy = false
    @State private var discarded = false
    @State private var savedTemplate: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        ScreenTitle(text: workout.name)
                        Spacer(minLength: 8)
                        menu
                    }
                    .padding(.top, 12)
                    Text(facts).font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted).frame(minHeight: 19).padding(.top, 20)
                    Image("FigureRest")
                        .resizable()
                        .scaledToFit()
                        // In the dark the figure stands on a panel, a little in from its edges.
                        .padding(.horizontal, scheme == .dark ? 12 : 0)
                        .padding(.vertical, scheme == .dark ? 10 : 0)
                        .frame(maxWidth: .infinity, maxHeight: Page.isNarrow ? 132 : 166)
                        .background(Color.againFigurePanel, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                    let gain = store.repGain(workout)
                    if let gain {
                        comparison(gain)
                    } else {
                        SectionLabel(text: "Logged exercises").padding(.top, 20).padding(.bottom, 10)
                    }
                    ForEach(workout.exercises) { exerciseRow($0) }
                    if let savedTemplate {
                        Label("Saved as template “\(savedTemplate)”", systemImage: "checkmark")
                            .font(.text(14))
                            .foregroundStyle(Color.againMuted)
                            .padding(.top, 14)
                    }
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            BigButton(title: "Done", enabled: !busy, action: leave)
            .padding(.horizontal, Page.margin)
            .padding(.vertical, 10)
        }
        .dialBackground()
        // This page can only go once the sheet over it has.
        .sheet(item: $panel, onDismiss: { if discarded { leave() } }) { p in
            VStack(alignment: .leading, spacing: 10) { panelView(p) }
                .fittedSheet()
                .interactiveDismissDisabled(busy)
        }
    }

    private var name: String { workout.name.isEmpty ? "workout" : workout.name }

    @ViewBuilder
    private func panelView(_ p: Panel) -> some View {
        switch p {
        case .discard:
            let n = workout.doneSetCount
            SheetHeading(title: "Discard \(name)?", detail: n == 1 ? "The 1 logged set will be lost. This cannot be undone."
                         : "All \(n) logged sets will be lost. This cannot be undone.")
                .padding(.bottom, 4)
            BigButton(title: busy ? "Discarding…" : "Discard workout", fill: .destructive, enabled: !busy, action: discard)
            BigButton(title: "Keep workout", fill: .ink, enabled: !busy) { panel = nil }
        case .discardFailed:
            failure("Couldn’t discard workout", "\(workout.name.isEmpty ? "The workout" : workout.name) is still in your history. Try again or keep it.", keep: "Keep workout", retry: discard)
        case .saveFailed:
            failure("Couldn’t save template", "The workout is unchanged. Try again.", keep: "Cancel", retry: saveTemplate)
        }
    }

    @ViewBuilder
    private func failure(_ title: String, _ detail: String, keep: String, retry: @escaping () -> Void) -> some View {
        SheetHeading(title: title, detail: detail).padding(.bottom, 4)
        BigButton(title: "Retry", enabled: !busy, action: retry)
        BigButton(title: keep, fill: .ink, enabled: !busy) { panel = nil }
    }

    private func leave() {
        store.tab = .workout
        dismiss()
    }

    /// On disk first, then the page goes.
    private func discard() {
        guard !busy else { return }
        busy = true
        Task {
            discarded = await store.removeWorkout(workout.id)
            busy = false
            panel = discarded ? nil : .discardFailed
        }
    }

    private func saveTemplate() {
        guard !busy else { return }
        busy = true
        Task {
            let t = await store.addTemplate(from: workout)
            busy = false
            savedTemplate = t?.name
            panel = t == nil ? .saveFailed : nil
        }
    }

    /// "Tue, Dec 15 · 28 min · 5 sets"
    private var facts: String {
        let n = workout.doneSetCount
        return [workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                Fmt.duration((workout.end ?? workout.start).timeIntervalSince(workout.start)),
                "\(n) \(n == 1 ? "set" : "sets")"].joined(separator: "  ·  ")
    }

    private var menu: some View {
        Menu {
            if savedTemplate == nil, !workout.exercises.isEmpty {
                Button(action: saveTemplate) {
                    Label("Save as template", systemImage: "plus.rectangle.on.rectangle")
                }
            }
            Button(role: .destructive) { panel = .discard } label: {
                Label("Discard workout", systemImage: "trash")
            }
        } label: {
            MoreDots()
        }
        .disabled(busy)
        .accessibilityLabel("More: save as template, discard")
    }

    @ViewBuilder
    private func comparison(_ g: RepGain) -> some View {
        let more = g.reps - g.last
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: g.name).padding(.bottom, 6)
            HStack(spacing: 28) {
                Text("\(g.reps) reps").font(.display(33, .bold).monospacedDigit()).tracking(-1.3).foregroundStyle(Color.againInk)
                if more > 0 {
                    Text("+\(more)")
                        .font(.display(28, .bold).monospacedDigit())
                        .foregroundStyle(Color.againOnPeach)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.againPeach, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Text("\(store.settings.unit.load(g.weightKg)) · \(TemplateItemRow.sets(g.sets)). Last time, \(g.last) reps at the same weight.")
                .font(.text(17))
                .lineSpacing(3)
                .foregroundStyle(Color.againMuted)
        }
        .padding(.top, 20)
        .padding(.bottom, 14)
        .accessibilityElement(children: .combine)
    }

    private func exerciseRow(_ ex: ExerciseEntry) -> some View {
        let done = ex.sets.filter(\.done)
        return TwoSided(title: ex.name, detail: Lift.line(done, store.logType(ex.name), store.settings.unit),
                        value: TemplateItemRow.sets(done.count))
    }
}

/// The same exercise at one weight for the same number of sets as last time: total reps may be compared.
struct RepGain: Equatable {
    var name: String
    var weightKg: Double
    var sets: Int
    var reps: Int
    var last: Int
}

extension WeightUnit {
    /// "135 lb"
    func load(_ kg: Double) -> String { "\(Fmt.number(fromKg(kg))) \(rawValue)" }
}

extension Lift {
    /// "135 lb × 5, 5, 6 · 145 lb × 3": sets in order, a run at one weight said once.
    static func line(_ sets: [SetEntry], _ type: LogType, _ unit: WeightUnit) -> String {
        guard type == .weightReps else {
            return sets.map { text($0, type, unit) }.joined(separator: ", ")
        }
        var runs: [(kg: Double?, reps: [String])] = []
        for s in sets {
            let r = s.reps.map(String.init) ?? "—"
            if let l = runs.last, l.kg == s.weightKg { runs[runs.count - 1].reps.append(r) } else { runs.append((s.weightKg, [r])) }
        }
        return runs.map { "\($0.kg.map(unit.load) ?? "—") × \($0.reps.joined(separator: ", "))" }.joined(separator: " · ")
    }
}

extension Store {
    /// The best fair comparison in a finished workout, or nil: weight and reps, one weight throughout,
    /// and as many sets at that weight last time (`earlierSets`). An exercise listed twice is one here too.
    func repGain(_ w: Workout) -> RepGain? {
        func one(_ done: [SetEntry]) -> (kg: Double, sets: Int, reps: Int)? {
            guard let kg = done.first?.weightKg, kg > 0,
                  done.allSatisfy({ abs(($0.weightKg ?? -1) - kg) < 0.01 && ($0.reps ?? 0) > 0 }) else { return nil }
            return (kg, done.count, done.reduce(0) { $0 + ($1.reps ?? 0) })
        }
        return RecordIndex.sessions(of: w, key: Self.exerciseKeys(customExercises)).compactMap { _, ex -> RepGain? in
            guard logType(ex.name) == .weightReps, let now = one(ex.sets), let last = one(earlierSets(ex.name, before: w)),
                  last.sets == now.sets, abs(last.kg - now.kg) < 0.01 else { return nil }
            return RepGain(name: ex.name, weightKg: now.kg, sets: now.sets, reps: now.reps, last: last.reps)
        }
        .max { $0.reps - $0.last < $1.reps - $1.last }
    }
}

#if DEBUG
extension Store {
    /// -demoSummary opens the summary on the newest finished workout (with -demoData: today's Leg day,
    /// which holds records). -demoSummaryEmpty does the same after renaming it as an empty workout
    /// (no template matches), so the bar offers Save as template.
    func demoSummary(_ args: [String]) {
        let empty = args.contains("-demoSummaryEmpty")
        guard empty || args.contains("-demoSummary"),
              let i = finished.indices.max(by: { finished[$0].start < finished[$1].start }) else { return }
        if empty { finished[i].name = Workout.defaultName(for: finished[i].start) }
        tab = .workout
        summary = finished[i]
    }
}
#endif
