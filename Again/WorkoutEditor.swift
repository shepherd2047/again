import SwiftUI

/// Edit a finished workout (design H09, H10, H13, H15, F05-F08, F11). Everything happens on a draft with
/// the same id; only Save writes, to disk first, and a failed write leaves the draft on screen.
/// The live workout and its rest are never touched.
struct WorkoutEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The workout is gone, so the page that opened the editor should go too.
    var onDelete: (String) -> Void
    @State private var edit: WorkoutEdit
    @State private var panel: Panel?
    /// Counts the details sheet's openings: each starts from the workout's own times.
    @State private var opened = 0
    @State private var editingSet: SetTarget?
    /// The set to ask about once its editor has closed.
    @State private var asking: SetTarget?
    @State private var showPicker = false
    @State private var removed: WorkoutEdit.Removed?
    @State private var busy = false
    @FocusState private var nameFocused: Bool

    private enum Panel: Identifiable, Equatable {
        case details, leave, failed, delete, deleteFailed, removeSet(SetTarget), readOnly(String), gone
        var id: String { "\(self)" }
    }

    /// The set being edited, or a new one that isn't in the draft yet.
    private struct SetTarget: Identifiable, Equatable {
        var exID: UUID
        var set: SetEntry
        var isNew: Bool
        var field: FieldKind
        /// New each time it opens, like `SetEditTarget`.
        let id = UUID()
    }

    init(workout: Workout, onDelete: @escaping (String) -> Void = { _ in }) {
        _edit = State(initialValue: WorkoutEdit(workout))
        self.onDelete = onDelete
    }

    var body: some View {
        let w = edit.workout
        VStack(spacing: 0) {
            HStack {
                SheetTextButton(title: "Cancel", enabled: !busy) {
                    nameFocused = false
                    if edit.isChanged { panel = .leave } else { dismiss() }
                }
                Spacer()
                SheetTextButton(title: "Save", enabled: edit.canSave && !busy, action: save)
            }
            .frame(height: 48)
            .padding(.horizontal, 22)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Edit workout").padding(.top, 12)
                    NameField(label: "Workout name", prompt: "—", text: $edit.workout.name,
                              error: edit.trimmedName.isEmpty ? "Enter a workout name." : nil, focus: $nameFocused)
                        .padding(.top, 20)
                    if w.exercises.isEmpty { noSets } else { sets(w) }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .dialBackground()
        .safeAreaInset(edge: .bottom) {
            if let removed {
                UndoBar(message: removed.message, undo: {
                    withAnimation(.easeOut(duration: 0.2)) { edit.restore(removed); self.removed = nil }
                }) { self.removed = nil }
                .padding(.horizontal, 22)
                .padding(.vertical, 6)
                .background(Color.againBackground)
                .task(id: removed.set.id) {
                    if await UndoBar.timeUp(removed.message) { withAnimation { self.removed = nil } }
                }
            }
        }
        .sheet(item: $panel) { panelView($0).id(opened) }
        .sheet(item: $editingSet, onDismiss: {
            if let t = asking { asking = nil; panel = .removeSet(t) }
        }) { setSheet($0).id($0.id) }
        .sheet(isPresented: $showPicker) {
            ExercisePicker(already: edit.workout.exercises.map(\.name)) { names in
                removed = nil
                edit.add(exercises: names)
            }
        }
        .calmMotion()
    }

    @ViewBuilder private var noSets: some View {
        SheetHeading(title: "No sets left", detail: "Add a set to save, or delete this workout from History.")
            .padding(.top, 20)
        BigButton(title: "+ Add exercises", fill: .ink) { nameFocused = false; showPicker = true }
            .padding(.top, 14)
        Button { nameFocused = false; panel = .delete } label: {
            Text("Delete workout…").font(.strong(17)).foregroundStyle(Color.againError)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .padding(.top, 10)
    }

    @ViewBuilder
    private func sets(_ w: Workout) -> some View {
        let unit = store.settings.unit
        Text(w.facts())
            .font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted)
            .padding(.top, 6)
        SheetTextButton(title: "Edit details") { nameFocused = false; opened += 1; panel = .details }
            .padding(.top, 4)
        ForEach(w.exercises) { e in
            let type = store.logType(e.name)
            let last = store.earlierSets(e.name, before: w)
            Text(e.name)
                .font(.display(21, .bold)).tracking(-0.52)
                .foregroundStyle(Color.againInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
                .padding(.bottom, 10)
            if e.sets.isEmpty {
                Text("Add a set to keep this exercise.").font(.text(14)).foregroundStyle(Color.againMuted)
            }
            ForEach(Array(e.sets.enumerated()), id: \.element.id) { i, s in
                HistorySetRow(number: i + 1, set: s, type: type, unit: unit,
                              last: i < last.count ? last[i] : nil, comparable: !last.isEmpty) { f in
                    open(SetTarget(exID: e.id, set: s, isNew: false, field: f))
                }
            }
            AddSetRow {
                open(SetTarget(exID: e.id, set: edit.newSet(in: e.id), isNew: true, field: type.fields.first ?? .reps))
            }
            .accessibilityLabel("Add a set to \(e.name)")
        }
        BigButton(title: "+ Add exercises", fill: .ink) { nameFocused = false; showPicker = true }
            .padding(.top, 10)
    }

    private func open(_ t: SetTarget) {
        nameFocused = false
        // A second quick tap on the same set, or on "+ Add set", leaves the open editor alone.
        if let o = editingSet, o.exID == t.exID, o.isNew == t.isNew, o.isNew || o.set.id == t.set.id { return }
        editingSet = t
    }

    @ViewBuilder
    private func setSheet(_ t: SetTarget) -> some View {
        if let e = edit.workout.exercises.first(where: { $0.id == t.exID }) {
            let number = t.isNew ? e.sets.count + 1 : (e.sets.firstIndex { $0.id == t.set.id } ?? 0) + 1
            let type = store.logType(e.name)
            EditSetSheet(name: e.name, position: "Set \(number)",
                         draft: SetDraft(t.set, type: type, unit: store.settings.unit),
                         kind: PanelKind(equipment: store.info(e.name)?.equipment, type: type),
                         equipment: store.info(e.name)?.equipment,
                         exerciseKey: store.exerciseKey(e.name), finished: true,
                         onRemove: t.isNew ? nil : { asking = t }) { d in
                removed = nil
                if t.isNew { edit.add(d, as: t.set, in: t.exID) } else { edit.apply(d, to: t.set.id, in: t.exID) }
            }
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func panelView(_ p: Panel) -> some View {
        let day = edit.original.start.formatted(.dateTime.month(.wide).day())
        VStack(alignment: .leading, spacing: 10) {
            switch p {
            case .details:
                DetailsPanel(times: WorkoutTimes(start: edit.workout.start, end: edit.workout.end),
                             cancel: { panel = nil }) { t in
                    edit.workout.start = t.start
                    edit.workout.end = t.end
                    panel = nil
                }
            case .leave:
                SheetHeading(title: "Discard edits?", detail: "The workout saved on \(day) will stay unchanged.")
                    .padding(.bottom, 4)
                BigButton(title: "Discard edits", fill: .destructive) { panel = nil; dismiss() }
                BigButton(title: "Keep editing", fill: .ink) { panel = nil }
            case .failed:
                SheetHeading(title: "Couldn’t save edits", detail: "Your original workout is unchanged. Your edits are still here.")
                    .padding(.bottom, 4)
                BigButton(title: "Retry", enabled: !busy, action: save)
                BigButton(title: "Keep editing", fill: .ink, enabled: !busy) { panel = nil }
            case .delete:
                DeleteWorkoutPanel(workout: edit.original, busy: busy, delete: delete) { panel = nil }
            case .deleteFailed:
                SheetHeading(title: "Couldn’t delete workout", detail: "\(edit.original.name) is still here. Try again or keep it.")
                    .padding(.bottom, 4)
                BigButton(title: "Retry", enabled: !busy, action: delete)
                BigButton(title: "Keep workout", fill: .ink, enabled: !busy) { panel = nil }
            case .readOnly(let title):
                SheetHeading(title: title, detail: store.readOnlyReason).padding(.bottom, 4)
                BigButton(title: "Back") { panel = nil }
            case .gone:
                SheetHeading(title: "Can’t save edits", detail: "\(originalName) was deleted.").padding(.bottom, 4)
                BigButton(title: "Back") { leaveDeleted() }
            case .removeSet(let t):
                let e = edit.workout.exercises.first { $0.id == t.exID }
                let type = store.logType(e?.name ?? "")
                SheetHeading(title: "Delete set \((e?.sets.firstIndex { $0.id == t.set.id } ?? 0) + 1)?",
                             detail: "\(Lift.text(t.set, type, store.settings.unit)) will be removed from \(e?.name ?? "this workout").")
                    .padding(.bottom, 4)
                BigButton(title: "Delete set", fill: .destructive) {
                    panel = nil
                    withAnimation(.easeOut(duration: 0.2)) { removed = edit.remove(t.set.id, in: t.exID) }
                }
                BigButton(title: "Cancel", fill: .ink) { panel = nil }
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled(busy)
    }

    // MARK: Writing

    private func save() {
        guard edit.canSave, !busy else { return }
        nameFocused = false
        guard edit.isChanged else { dismiss(); return }
        // Trying would fail every time, so there is nothing to retry.
        guard store.readOnlyReason == nil else { panel = .readOnly("Can’t save edits"); return }
        busy = true
        Task {
            let ok = await store.saveEdited(edit.result)
            busy = false
            if ok {
                panel = nil
                dismiss()
            } else {
                // Deleted while this waited: a Retry could not work.
                panel = store.workout(edit.original.id) == nil ? .gone : .failed
            }
        }
    }

    private var originalName: String { edit.original.name.isEmpty ? "Workout" : edit.original.name }

    private func leaveDeleted() {
        panel = nil
        dismiss()
        onDelete(originalName)
    }

    private func delete() {
        guard !busy else { return }
        guard store.readOnlyReason == nil else { panel = .readOnly("Can’t delete workout"); return }
        busy = true
        Task {
            let ok = await store.removeWorkout(edit.original.id)
            busy = false
            if ok {
                leaveDeleted()
            } else {
                panel = .deleteFailed
            }
        }
    }
}

/// When the workout was (H10, H13, F06). Works on a copy: only Done hands it back. One day shows a date
/// and two times; a workout past midnight, or one that ends before it starts, shows both dates.
private struct DetailsPanel: View {
    @State var times: WorkoutTimes
    let cancel: () -> Void
    let done: (WorkoutTimes) -> Void
    @State private var open: Field?
    /// Both dates spelled out. Settled when a picker closes, so fields don't move under the wheels.
    @State private var bothDates: Bool

    private enum Field { case date, start, end }

    init(times: WorkoutTimes, cancel: @escaping () -> Void, done: @escaping (WorkoutTimes) -> Void) {
        _times = State(initialValue: times)
        _bothDates = State(initialValue: Self.needsDates(times))
        self.cancel = cancel
        self.done = done
    }

    private static func needsDates(_ t: WorkoutTimes) -> Bool { t.crossesDays() || t.endsTooEarly }

    var body: some View {
        let problem = times.problem()
        let startWrong = problem != nil && !times.endsTooEarly && times.start > .now
        SheetBar(title: "Details", cancel: cancel, done: "Done", enabled: problem == nil) { done(times) }
        VStack(alignment: .leading, spacing: 6) {
            if !bothDates {
                field(.date, "Date", times.start.formatted(.dateTime.month(.abbreviated).day().year()))
                if open == .date {
                    wheels(Binding(get: { times.start }, set: { times.move(to: $0) }), .date)
                }
            }
            field(.start, "Start", text(times.start), wrong: startWrong)
            if open == .start { wheels($times.start, bothDates ? [.date, .hourAndMinute] : .hourAndMinute) }
            field(.end, "End", times.end.map(text) ?? "—", wrong: problem != nil && !startWrong)
            if open == .end {
                // Always with the day: that is how a workout is said to end after midnight.
                wheels(Binding(get: { times.end ?? times.start }, set: { times.end = $0 }), [.date, .hourAndMinute])
            }
            if let problem {
                Text(problem).font(.text(17, .regular)).foregroundStyle(Color.againError)
            } else {
                if let d = times.duration {
                    Text("Duration · \(Fmt.duration(d))").font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted)
                }
                if times.crossesDays() {
                    Text("This workout appears under \(times.start.formatted(.dateTime.month(.wide).day())).")
                        .font(.text(17, .regular)).foregroundStyle(Color.againMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: open) { bothDates = Self.needsDates(times) }
        .onChange(of: times) { if Self.needsDates(times), open == .end { bothDates = true } }
    }

    private func text(_ d: Date) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        return bothDates ? "\(d.formatted(.dateTime.month(.abbreviated).day())) · \(time)" : time
    }

    private func field(_ f: Field, _ label: String, _ value: String, wrong: Bool = false) -> some View {
        let on = open == f
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button { withAnimation(.easeOut(duration: 0.2)) { open = on ? nil : f } } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.text(14)).foregroundStyle(Color.againMuted)
                Text(value).font(.strong(17).monospacedDigit()).foregroundStyle(wrong ? Color.againError : Color.againInk)
            }
            .padding(.horizontal, 15)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .overlay { shape.strokeBorder(wrong ? Color.againError : on ? Color.againAccent : Color.againFieldBorder, lineWidth: wrong || on ? 2 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .combine)
    }

    private func wheels(_ date: Binding<Date>, _ parts: DatePickerComponents) -> some View {
        // No upper limit: the wheels would then show another time than the one that is set.
        DatePicker("", selection: date, displayedComponents: parts)
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .frame(height: 160)
            .clipped()
    }
}
