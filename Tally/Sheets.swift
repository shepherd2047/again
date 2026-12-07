import SwiftUI

// MARK: - Finish summary

/// Full-screen summary shown right after a workout is finished.
/// Done is the only primary action and leads back to Start; Save as template and Discard sit behind ⋯.
/// After a workout that didn't come from a template, Save as template also takes the left slot of the bar.
struct SummarySheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var confirmDiscard = false
    @State private var savedTemplate: String?

    var body: some View {
        let unit = store.settings.unit
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ScreenTitle(text: workout.name)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)

                    HStack(spacing: 12) {
                        StatBlock(value: Fmt.duration((workout.end ?? .now).timeIntervalSince(workout.start)), label: "Duration")
                        StatBlock(value: "\(workout.doneSetCount)", label: "Sets")
                        StatBlock(value: "\(Fmt.grouped(unit.fromKg(store.volumeKg(workout))))", label: "Volume, \(unit.rawValue)")
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    records(unit: unit)
                    week
                    exercises(unit: unit)
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            bottomBar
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

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.tallyMuted)
            Text("Saved · \((workout.end ?? workout.start).formatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute()))")
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Menu {
                if savedTemplate == nil {
                    Button { saveTemplate() } label: {
                        Label("Save as template", systemImage: "plus.rectangle.on.rectangle")
                    }
                }
                Button(role: .destructive) { confirmDiscard = true } label: {
                    Label("Discard workout", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.tallyInk)
                    .frame(width: 40, height: 40)
                    .raised(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .accessibilityLabel("More: save as template, discard")
        }
        .padding(.leading, 24)
        .padding(.trailing, 14)
        .frame(minHeight: 44)
    }

    // MARK: Records

    /// The sets in this workout that set a record (the same ones the Dashboard lists),
    /// each with the best it beat.
    @ViewBuilder
    private func records(unit: WeightUnit) -> some View {
        let ids = store.prSetIDs(workout)
        let rows: [(name: String, set: SetEntry, beat: SetEntry?, type: LogType)] = workout.exercises.flatMap { e in
            e.sets.filter { ids.contains($0.id) }.map { s in
                let type = store.logType(e.name)
                return (e.name, s, priorBest(e.name, type), type)
            }
        }
        if !rows.isEmpty {
            SectionLabel(text: "Records")
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.set.id) { i, r in
                    if i > 0 { Hairline() }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Color.tallyAccent)
                        Text("\(r.name) \(Self.setText(r.set, r.type, unit))")
                            .font(.text(15, .semibold).monospacedDigit())
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 8)
                        if let b = r.beat {
                            Text("beats \(Self.setText(b, r.type, unit))")
                                .font(.text(14).monospacedDigit())
                                .foregroundStyle(Color.tallyMuted)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .accessibilityElement(children: .combine)
                }
            }
            .raised(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    /// Best set of this exercise in workouts before this one, by the record score.
    private func priorBest(_ name: String, _ type: LogType) -> SetEntry? {
        store.sessions(name)
            .filter { $0.workoutID != workout.id && $0.date < workout.start }
            .flatMap(\.sets)
            .compactMap { s in Lift.score(s, type).map { (s, $0) } }
            .max { $0.1 < $1.1 }?.0
    }

    // MARK: This week

    /// Monday-to-Sunday ticks (tall on days with a workout, today in accent) and progress
    /// toward the weekly goal, counted as the Dashboard counts it.
    private var week: some View {
        let cal = Calendar.mondayFirst
        let weekStart = cal.startOfWeek(.now)
        let today = cal.startOfDay(for: .now)
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: weekStart) ?? weekStart }
        let trained = Set(store.finished.filter { $0.start >= weekStart }.map { cal.startOfDay(for: $0.start) })
        let done = store.weekSummaries(1).first?.workouts ?? 0
        let goal = store.settings.weeklyGoal
        let note: String = done < goal
            ? (goal - done == 1 ? "one more to hit your goal" : "\(goal - done) more to hit your goal")
            : done == goal ? "goal met" : "goal beaten"
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "This week")
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)
            HStack(spacing: 14) {
                HStack(alignment: .center, spacing: 7) {
                    ForEach(days, id: \.self) { d in
                        let on = trained.contains(d)
                        let isToday = d == today
                        Capsule()
                            .fill(on ? (isToday ? Color.tallyAccent : Color.tallyInk) : Color.tallyTickMinor)
                            .shadow(color: on && isToday ? Color.tallyAccent.opacity(0.6) : .clear, radius: 4)
                            .frame(width: 5, height: on ? 26 : 10)
                    }
                }
                .accessibilityHidden(true)
                (Text("\(done) of \(goal)").font(.text(14, .semibold)).foregroundStyle(Color.tallyInk)
                 + Text(" · \(note)").font(.text(14)).foregroundStyle(Color.tallyMuted))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(height: 56)
            .well(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("This week: \(done) of \(goal) workouts, \(note)")
        }
    }

    // MARK: Exercises

    @ViewBuilder
    private func exercises(unit: WeightUnit) -> some View {
        if !workout.exercises.isEmpty {
            SectionLabel(text: "Exercises")
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { i, ex in
                    if i > 0 { Hairline() }
                    let done = ex.sets.filter(\.done)
                    let type = store.logType(ex.name)
                    let best = done.compactMap { s in Lift.score(s, type).map { (s, $0) } }.max { $0.1 < $1.1 }?.0
                    HStack(spacing: 8) {
                        Text(ex.name)
                            .font(.text(15, .semibold))
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        (Text("\(done.count) \(done.count == 1 ? "set" : "sets")")
                         + Text(best == nil ? "" : " · best ")
                         + Text(best.map { Self.setText($0, type, unit) } ?? "")
                            .font(.text(14, .semibold)).foregroundColor(Color.tallyInk))
                            .font(.text(14))
                            .monospacedDigit()
                            .foregroundStyle(Color.tallyMuted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
            }
            .raised(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    // MARK: Bottom bar

    /// No template has this workout's name: an empty workout, or a repeat of one.
    private var offersTemplate: Bool {
        savedTemplate == nil && !workout.exercises.isEmpty
            && !store.templates.contains { $0.name.caseInsensitiveCompare(workout.name) == .orderedSame }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let savedTemplate {
                Label("Saved as template “\(savedTemplate)”", systemImage: "checkmark")
                    .font(.text(13))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .transition(.opacity)
            }
            HStack(spacing: 10) {
                if offersTemplate {
                    Button { saveTemplate() } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "plus.rectangle.on.rectangle")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Save as\ntemplate")
                                .font(.text(12, .semibold))
                                .multilineTextAlignment(.center)
                                .lineSpacing(-2)
                        }
                        .foregroundStyle(Color.tallyInk)
                        .frame(width: 86, height: 62)
                        .raised(Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Save as template")
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
                BigButton(title: "Done") {
                    store.tab = .workout
                    dismiss()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .animation(.snappy(duration: 0.25), value: savedTemplate)
    }

    private func saveTemplate() {
        savedTemplate = store.saveTemplate(from: workout).name
    }

    /// "110 × 5": the compact record text with spaced multiplication.
    static func setText(_ s: SetEntry, _ type: LogType, _ unit: WeightUnit) -> String {
        Lift.text(s, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ")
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
