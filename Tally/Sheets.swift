import SwiftUI

// MARK: - Finish summary

/// Shown right after a workout is saved (design E07, E08): one comparison with last time where there is
/// a fair one, and what was logged. Done goes back to Train; saving it as a template and discarding
/// it sit behind the dots.
struct SummarySheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var confirmDiscard = false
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
                    Text(facts).font(.text(14).monospacedDigit()).foregroundStyle(Color.tallyMuted).frame(minHeight: 19).padding(.top, 20)
                    Image("FigureRest")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: Page.isNarrow ? 132 : 166)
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
                            .foregroundStyle(Color.tallyMuted)
                            .padding(.top, 14)
                    }
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            BigButton(title: "Done") {
                store.tab = .workout
                dismiss()
            }
            .padding(.horizontal, Page.margin)
            .padding(.vertical, 10)
        }
        .dialBackground()
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) {
                store.discardFinished(workout.id)
                store.tab = .workout
                dismiss()
            }
        } message: {
            Text("It will be removed and can't be recovered.")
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
                Button { savedTemplate = store.saveTemplate(from: workout).name } label: {
                    Label("Save as template", systemImage: "plus.rectangle.on.rectangle")
                }
            }
            Button(role: .destructive) { confirmDiscard = true } label: {
                Label("Discard workout", systemImage: "trash")
            }
        } label: {
            MoreDots()
        }
        .accessibilityLabel("More: save as template, discard")
    }

    @ViewBuilder
    private func comparison(_ g: RepGain) -> some View {
        let more = g.reps - g.last
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: g.name).padding(.bottom, 6)
            HStack(spacing: 28) {
                Text("\(g.reps) reps").font(.display(33, .bold).monospacedDigit()).tracking(-1.3).foregroundStyle(Color.tallyInk)
                if more > 0 {
                    Text("+\(more)")
                        .font(.display(28, .bold).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.tallyPeach, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Text("\(store.settings.unit.load(g.weightKg)) · \(TemplateItemRow.sets(g.sets)). Last time, \(g.last) reps at the same weight.")
                .font(.text(17))
                .lineSpacing(3)
                .foregroundStyle(Color.tallyMuted)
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
    /// and as many sets at that weight the last time the exercise was done.
    func repGain(_ w: Workout) -> RepGain? {
        func one(_ ex: ExerciseEntry) -> (kg: Double, sets: Int, reps: Int)? {
            let done = ex.sets.filter(\.done)
            guard let kg = done.first?.weightKg, kg > 0,
                  done.allSatisfy({ abs(($0.weightKg ?? -1) - kg) < 0.01 && ($0.reps ?? 0) > 0 }) else { return nil }
            return (kg, done.count, done.reduce(0) { $0 + ($1.reps ?? 0) })
        }
        let earlier = historyNewestFirst.filter { $0.id != w.id && $0.start < w.start }
        return w.exercises.compactMap { ex -> RepGain? in
            guard logType(ex.name) == .weightReps, let now = one(ex) else { return nil }
            let was = earlier.lazy.compactMap { past in
                past.exercises.first { $0.name.caseInsensitiveCompare(ex.name) == .orderedSame && $0.sets.contains(where: \.done) }
            }.first
            guard let was, let last = one(was), last.sets == now.sets, abs(last.kg - now.kg) < 0.01 else { return nil }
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
