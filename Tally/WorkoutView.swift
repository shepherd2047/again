import SwiftUI

/// The live workout screen, "Dial" layout in three zones: the exercise rail, one raised panel for
/// the set (weight and set number as equal numerals, then the plates, ruler and reps), and one
/// bar for the thumb: a raised secondary on the left (End, Cancel or Add) and the primary on the
/// right (Log set, Skip rest, Save set, Finish workout).
struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var showAddExercise = false
    @State private var pickerPreselected: [String] = []
    @State private var showDiscard = false
    @State private var showRename = false
    @State private var showNote = false
    @State private var showReorder = false
    @State private var showEnd = false
    /// Run once the End sheet has gone (finish or discard), so two sheets never overlap.
    @State private var afterEnd: EndChoice?
    @State private var draft = ""
    /// The logged set being fixed, with its values from before the edit (for Cancel).
    @State private var editing: EditingSet?
    private static let rpeValues: [Double] = Array(stride(from: 10.0, through: 6.0, by: -0.5))
    /// Weight and set number share one size, so the top line reads as two equal numerals.
    private static let heroSize: CGFloat = 88

    struct EditingSet: Equatable {
        var exID: UUID
        var setID: UUID
        var original: SetEntry
    }

    enum EndChoice { case finish, discard }

    var body: some View {
        let w = store.active ?? Workout(name: "", start: .now)
        let ex = currentExercise(w)
        VStack(spacing: 0) {
            header(w)
                .padding(.leading, 32)
                .padding(.trailing, 16)
                .padding(.top, 4)
            rail(w, selected: ex?.id)
                .padding(.horizontal, 16)
                .padding(.top, 8)
            panel(ex, in: w)
                .padding(16)
                .frame(maxHeight: .infinity)
        }
        .dialBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.pad.focus != nil {
                NumberPad().transition(.move(edge: .bottom))
            } else {
                bottomBar(ex, in: w)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .animation(.snappy(duration: 0.25), value: store.pad.focus != nil)
        .animation(.easeInOut(duration: 0.25), value: store.rest.isActive)
        .animation(.easeInOut(duration: 0.2), value: editing)
        .onChange(of: ex?.id) { _, id in
            if let e = editing, e.exID != id { editing = nil }
        }
        .sheet(isPresented: $showAddExercise) { ExercisePicker(preselected: pickerPreselected) { store.addExercises($0) } }
        .sheet(isPresented: $showReorder) { ReorderExercisesSheet() }
        .sheet(isPresented: $showEnd, onDismiss: {
            let choice = afterEnd
            afterEnd = nil
            switch choice {
            case .finish?: finish()
            case .discard?: editing = nil; store.discard()
            case nil: break
            }
        }) {
            EndWorkoutSheet(workout: w,
                            onKeepGoing: { showEnd = false },
                            onFinish: { guard afterEnd == nil else { return }; afterEnd = .finish; showEnd = false },
                            onDiscard: { guard afterEnd == nil else { return }; afterEnd = .discard; showEnd = false })
        }
        .confirmationDialog("Discard this workout?", isPresented: $showDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { editing = nil; store.discard() }
        } message: {
            Text("Everything logged in this workout will be lost.")
        }
        .alert("Rename workout", isPresented: $showRename) {
            TextField("Workout name", text: $draft)
            Button("Save") {
                let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.active?.name = name }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Note", isPresented: $showNote) {
            TextField("e.g. belt on the top set", text: $draft)
            Button("Save") {
                if let id = ex?.id {
                    let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.updateExercise(id) { $0.note = note }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        #if DEBUG
        .task { demoSetup() }
        #endif
    }

    // MARK: Selection

    private func currentExercise(_ w: Workout) -> ExerciseEntry? { store.currentExercise(in: w) }

    /// The set the panel shows: the undone set the pad is on, else the first undone set.
    private func heroIndex(_ ex: ExerciseEntry) -> Int? {
        if let f = store.pad.focus, f.exID == ex.id,
           let i = ex.sets.firstIndex(where: { $0.id == f.setID }), !ex.sets[i].done {
            return i
        }
        return ex.sets.firstIndex { !$0.done }
    }

    private func select(_ id: UUID) {
        store.padDone()
        withAnimation(.easeInOut(duration: 0.2)) { store.selectedExerciseID = id }
    }

    /// The set being edited, if it belongs to this exercise and still exists.
    private func editIndex(_ ex: ExerciseEntry?) -> Int? {
        guard let e = editing, let ex, e.exID == ex.id else { return nil }
        return ex.sets.firstIndex { $0.id == e.setID }
    }

    // MARK: Editing a logged set

    /// Steps back to a logged set: the panel loads its weight and reps, the bar offers Cancel
    /// and Save. Moving to another logged set keeps the changes made so far.
    private func beginEdit(_ exID: UUID, _ index: Int) {
        guard let ex = store.exercise(exID), ex.sets.indices.contains(index), ex.sets[index].done else { return }
        store.padDone()
        if store.selectedExerciseID != exID { store.selectedExerciseID = exID }
        editing = EditingSet(exID: exID, setID: ex.sets[index].id, original: ex.sets[index])
    }

    /// Keeps the changes and returns to the current set.
    private func saveEdit() {
        store.padDone()
        editing = nil
    }

    /// Puts the set back as it was logged and returns to the current set.
    private func cancelEdit() {
        store.padDone()
        if let e = editing { store.updateSet(e.exID, e.setID) { $0 = e.original } }
        editing = nil
    }

    private func finish() {
        editing = nil
        store.finish()
    }

    // MARK: Header and exercise rail

    private func header(_ w: Workout) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(w.name)
                .font(.display(17))
                .foregroundStyle(Color.tallyInk)
                .lineLimit(1)
            TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                Text(Fmt.elapsed(ctx.date.timeIntervalSince(w.start)))
                    .font(.text(15).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .fixedSize()
            }
            .accessibilityLabel("Elapsed time")
            Spacer(minLength: 8)
            Menu {
                Button { draft = w.name; showRename = true } label: { Label("Rename", systemImage: "pencil") }
                Button { store.padDone(); showReorder = true } label: {
                    Label("Reorder exercises", systemImage: "arrow.up.arrow.down")
                }
                .disabled(w.exercises.count < 2)
                Button { store.padDone(); showAddExercise = true } label: { Label("Add exercise", systemImage: "plus") }
                Divider()
                Button(role: .destructive) { showDiscard = true } label: { Label("Discard workout", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.tallyInk)
                    .frame(width: 40, height: 40)
                    .raised(Circle())
                    .contentShape(Circle())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Workout options")
        }
        .frame(height: 44)
    }

    /// The exercise rail: one well, the current exercise as the knob with its set pips, the
    /// others as names; the one to do next carries a NEXT tag. Touch and hold for move/remove.
    private func rail(_ w: Workout, selected: UUID?) -> some View {
        let next = upNext(after: selected, in: w)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                        let isSel = e.id == selected
                        Button { select(e.id) } label: {
                            railItem(e, current: isSel, next: e.id == next)
                        }
                        .buttonStyle(PressStyle())
                        .contextMenu {
                            Button { withAnimation { store.moveUp(e.id) } } label: {
                                Label("Move left", systemImage: "arrow.left")
                            }
                            .disabled(i == 0)
                            Button(role: .destructive) { withAnimation { store.removeExercise(e.id) } } label: {
                                Label("Remove exercise", systemImage: "trash")
                            }
                        }
                        .id(e.id)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(exerciseA11y(e, current: isSel, next: e.id == next))
                        .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
                    }
                    Button { store.padDone(); showAddExercise = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(width: 44, height: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Add exercise")
                }
                .padding(4)
            }
            .scrollIndicators(.hidden)
            .frame(height: 56)
            .clipShape(Capsule())
            .well(Capsule())
            .onChange(of: selected) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private func railItem(_ e: ExerciseEntry, current: Bool, next: Bool) -> some View {
        let done = e.sets.filter(\.done).count
        let total = e.sets.count
        let finished = total > 0 && done == total
        if current {
            HStack(spacing: 8) {
                Circle().fill(Color.tallyAccent).frame(width: 8, height: 8)
                Text(e.name)
                    .font(.text(15, .semibold))
                    .lineLimit(1)
                if total > 0 && total <= 8 {
                    HStack(spacing: 4) {
                        ForEach(0..<total, id: \.self) { k in
                            Capsule().fill(Color.tallyOnKnob.opacity(k < done ? 1 : 0.25)).frame(width: 8, height: 4)
                        }
                    }
                    .padding(.leading, 4)
                } else {
                    Text("\(done)/\(total)").font(.text(12, .semibold).monospacedDigit())
                }
            }
            .foregroundStyle(Color.tallyOnKnob)
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(height: 48)
            .knob(Capsule())
            .contentShape(Capsule())
        } else {
            HStack(spacing: 8) {
                Text(e.name)
                    .font(.text(15, .semibold))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                if finished {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.tallyMuted)
                } else if next {
                    NextTag()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 48)
            .contentShape(Capsule())
        }
    }

    private func exerciseA11y(_ e: ExerciseEntry, current: Bool, next: Bool) -> String {
        let done = e.sets.filter(\.done).count
        var parts = [e.name, "\(done) of \(e.sets.count) sets done"]
        if current { parts.append("current") } else if next { parts.append("up next") }
        return parts.joined(separator: ", ")
    }

    /// The exercise to do after `id` (see `Store.upNext`): A → B → A for supersets.
    private func upNext(after id: UUID?, in w: Workout) -> UUID? { store.upNext(after: id, in: w) }

    /// The exercise the rail marks "Next" (wraps round, skips finished ones).
    private func nextExercise(after ex: ExerciseEntry, in w: Workout) -> ExerciseEntry? {
        upNext(after: ex.id, in: w).flatMap { id in w.exercises.first { $0.id == id } }
    }

    // MARK: Panel

    @ViewBuilder
    private func panel(_ ex: ExerciseEntry?, in w: Workout) -> some View {
        Group {
            if let ex {
                if let i = editIndex(ex), let e = editing {
                    setPanel(ex, index: i, edit: e)
                } else if store.rest.isActive {
                    restPanel(ex, in: w)
                } else if let i = heroIndex(ex) {
                    setPanel(ex, index: i, edit: nil)
                } else if w.allSetsLogged {
                    allDonePanel(ex, in: w)
                } else {
                    exerciseDonePanel(ex, in: w)
                }
            } else {
                emptyState
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .raised(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }

    /// The current set, or (with `edit`) a logged set being fixed.
    @ViewBuilder
    private func setPanel(_ ex: ExerciseEntry, index: Int, edit: EditingSet?) -> some View {
        let s = ex.sets[index]
        let sug = store.suggestion(ex.id, index: index)
        let unit = store.settings.unit
        let type = store.logType(ex.name)
        let fields = type.fields
        let last = store.lastSets(for: ex.name)
        let lastSet = index < last.count && last[index].done ? last[index] : nil
        let key = "\(ex.id)-\(s.id)"
        let kg = s.weightKg ?? sug.weightKg
        VStack(alignment: .leading, spacing: 0) {
            if let edit {
                editingRow(ex, index: index, original: edit.original)
                    .padding(.bottom, 16)
            }
            topLine(ex, s, sug, index: index, type: type, unit: unit, editing: edit != nil)
                .fixedSize(horizontal: false, vertical: true)
            metaLine(ex, index: index, edit: edit, lastSet: lastSet, kg: kg, type: type, unit: unit)
                .frame(height: 28)
                .padding(.top, 8)
            platesLine(ex, s, sug, type: type, unit: unit, lastSet: lastSet, best: last.filter(\.done).compactMap(\.seconds).max())
                .id(key)
                .frame(minHeight: 40)
                .padding(.top, 8)
            Spacer(minLength: 16)
            if fields.contains(.weight) {
                WeightRuler(valueKg: kg ?? 0, lastKg: lastSet?.weightKg, unit: unit) { v in
                    store.updateSet(ex.id, s.id) { $0.weightKg = v }
                }
                .id(key)
                Spacer(minLength: 16)
            } else if fields != [.reps] {
                VStack(spacing: 8) {
                    ForEach(fields, id: \.self) { k in stepperRow(ex.id, s, sug, k, unit: unit) }
                }
                Spacer(minLength: 16)
            }
            if fields.contains(.reps) {
                HStack(spacing: 0) {
                    CapLabel(text: "Reps")
                    Spacer(minLength: 8)
                    noteAndRPE(ex, setID: s.id)
                }
                .frame(height: 28)
                RepsPicker(value: s.reps ?? sug.reps ?? 8) { r in
                    store.updateSet(ex.id, s.id) { $0.reps = r }
                }
                .id(key)
                .padding(.top, 4)
            } else {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    noteAndRPE(ex, setID: s.id)
                }
                .frame(height: 28)
            }
        }
    }

    /// "EDITING  Set 2 · logged 13:58          Back to set 3 ›"
    private func editingRow(_ ex: ExerciseEntry, index: Int, original: SetEntry) -> some View {
        let logged = original.loggedAt.map { " · logged \($0.formatted(date: .omitted, time: .shortened))" } ?? " · logged"
        let current = ex.sets.firstIndex { !$0.done }
        return HStack(spacing: 8) {
            KnobTag(text: "EDITING")
            Text("Set \(index + 1)\(logged)")
                .font(.text(13))
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button { saveEdit() } label: {
                Text(current.map { "Back to set \($0 + 1) ›" } ?? "Done ›")
                    .font(.text(13, .semibold))
                    .foregroundStyle(Color.tallyInk)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(height: 28)
    }

    /// Weight (or the first field) and SET n/m as equal numerals, an engraved line between.
    private func topLine(_ ex: ExerciseEntry, _ s: SetEntry, _ sug: SetEntry, index: Int,
                         type: LogType, unit: WeightUnit, editing: Bool) -> some View {
        let fields = type.fields
        let primary: FieldKind = fields.contains(.weight) ? .weight : fields[0]
        let size = Self.heroSize
        let prevDone = index > 0 && ex.sets[index - 1].done
        let hasNext = index + 1 < ex.sets.count
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                CapLabel(text: fieldLabel(primary, type: type, unit: unit))
                    .frame(height: 28)
                numeral(FieldRef(exID: ex.id, setID: s.id, kind: primary),
                        value: fieldValue(primary, s, sug, unit: unit), unit: "", size: size,
                        inset: 0, expand: false, splitFraction: primary == .weight, showUnit: false)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Groove(height: 80)
                .padding(.top, 36)
                .padding(.horizontal, 12)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    CapLabel(text: "Set", color: editing ? .tallyMuted : .tallyAccent)
                    Spacer(minLength: 8)
                    setStep("chevron.left", "Previous set", enabled: prevDone) { beginEdit(ex.id, index - 1) }
                    setStep("chevron.right", "Next set", enabled: editing && hasNext) {
                        if ex.sets[index + 1].done { beginEdit(ex.id, index + 1) } else { saveEdit() }
                    }
                }
                .frame(height: 28)
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text("\(index + 1)")
                        .font(.display(size, .bold).monospacedDigit())
                        .tracking(-size * 0.05)
                        .foregroundStyle(Dial.heroFill)
                    Text("/\(ex.sets.count)")
                        .font(.display(34, .bold).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                }
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Set \(index + 1) of \(ex.sets.count)")
            }
            .fixedSize()
        }
    }

    private func setStep(_ symbol: String, _ a11y: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.tallyInk)
                .frame(width: 28, height: 28)
                .raised(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(a11y)
    }

    private func fieldLabel(_ k: FieldKind, type: LogType, unit: WeightUnit) -> String {
        switch k {
        case .weight: type.weightLabel(unit)
        case .reps: "Reps"
        case .seconds: "Time"
        case .distance: unit.distanceLabel
        }
    }

    private func fieldValue(_ k: FieldKind, _ s: SetEntry, _ sug: SetEntry, unit: WeightUnit) -> String {
        switch k {
        case .weight: Fmt.number(unit.fromKg(s.weightKg ?? sug.weightKg ?? 0))
        case .reps: (s.reps ?? sug.reps).map(String.init) ?? "0"
        case .seconds: (s.seconds ?? sug.seconds).map { Fmt.clock(Double($0)) } ?? "0:00"
        case .distance: (s.distanceM ?? sug.distanceM).map { Fmt.number(unit.fromMetres($0)) } ?? "0"
        }
    }

    /// Delta vs last time (or, while editing, what was logged) on the left; logged sets as
    /// chips on the right. A chip steps back to that set.
    private func metaLine(_ ex: ExerciseEntry, index: Int, edit: EditingSet?, lastSet: SetEntry?,
                          kg: Double?, type: LogType, unit: WeightUnit) -> some View {
        HStack(spacing: 12) {
            Group {
                if let edit {
                    (Text("Logged as ").foregroundStyle(Color.tallyMuted)
                     + Text(liftText(edit.original, type, unit)).font(.text(13, .semibold)).foregroundStyle(Color.tallyInk))
                } else {
                    deltaLine(lastSet, type: type, unit: unit, currentKg: kg)
                }
            }
            .font(.text(13).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .layoutPriority(1)
            Spacer(minLength: 0)
            setChips(ex, selected: edit?.setID, trailing: true)
        }
    }

    /// "↑ 5 kg vs last time", "↓ 5 kg less assist", else "Last time 105 × 5". Nothing without history.
    @ViewBuilder
    private func deltaLine(_ last: SetEntry?, type: LogType, unit: WeightUnit, currentKg: Double?) -> some View {
        if let l = last {
            let diff = (currentKg.map(unit.fromKg) ?? 0) - (l.weightKg.map(unit.fromKg) ?? 0)
            if type == .weightReps || type == .weightedBodyweight, currentKg != nil, l.weightKg != nil, diff > 0.001 {
                Text("\(Text("↑").font(.text(13, .bold)).foregroundStyle(Color.tallyAccent)) \(Text("\(Fmt.number(diff)) \(unit.rawValue)").font(.text(13, .semibold)).foregroundStyle(Color.tallyInk)) vs last time")
                    .foregroundStyle(Color.tallyMuted)
            } else if type == .assistedBodyweight, currentKg != nil, l.weightKg != nil, diff < -0.001 {
                Text("\(Text("↓").font(.text(13, .bold)).foregroundStyle(Color.tallyAccent)) \(Text("\(Fmt.number(-diff)) \(unit.rawValue)").font(.text(13, .semibold)).foregroundStyle(Color.tallyInk)) less assist")
                    .foregroundStyle(Color.tallyMuted)
            } else {
                Text("Last time \(liftText(l, type, unit))")
                    .foregroundStyle(Color.tallyMuted)
            }
        }
    }

    private func liftText(_ s: SetEntry, _ type: LogType, _ unit: WeightUnit) -> String {
        Lift.text(s, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ")
    }

    /// The exercise's logged sets as small chips ("2  110 × 5 PR"). The one being edited is the knob.
    private func setChips(_ ex: ExerciseEntry, selected: UUID?, trailing: Bool) -> some View {
        let row = HStack(spacing: 8) {
            ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                if s.done { setChip(ex, index: i, selected: s.id == selected) }
            }
        }
        .padding(.vertical, 6)
        return ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row.padding(.horizontal, 2) }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(trailing ? .trailing : .leading)
        }
    }

    private func setChip(_ ex: ExerciseEntry, index i: Int, selected: Bool) -> some View {
        let s = ex.sets[i]
        let type = store.logType(ex.name)
        let unit = store.settings.unit
        // Vermilion stays off while editing (the PR tag hides).
        let pr = editing == nil && records(ex).ids.contains(s.id)
        return Button { beginEdit(ex.id, i) } label: {
            HStack(spacing: 6) {
                Text("\(i + 1)")
                    .foregroundStyle(selected ? Color.tallyOnKnob.opacity(0.55) : Color.tallyMuted)
                Text(liftText(s, type, unit))
                    .foregroundStyle(selected ? Color.tallyOnKnob : Color.tallyInk)
                if pr {
                    Text("PR").font(.text(11, .bold)).foregroundStyle(Color.tallyAccent)
                }
            }
            .font(.text(13, .semibold).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background {
                if selected { Color.clear.knob(Capsule()) } else { Color.clear.raised(Capsule()) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Set \(i + 1), \(Lift.text(s, type, unit))\(pr ? ", record" : "")")
        .accessibilityHint(selected ? "Editing" : "Edit this set")
    }

    /// The small load drawing, "25 + 20 / side · the note", and + to add a set.
    private func platesLine(_ ex: ExerciseEntry, _ s: SetEntry, _ sug: SetEntry, type: LogType,
                            unit: WeightUnit, lastSet: SetEntry?, best: Int?) -> some View {
        let fields = type.fields
        let load = LoadGraphic.kind(equipment: store.info(ex.name)?.equipment, type: type)
        let (value, last): (Double, Double?) = {
            if fields.contains(.weight) { return (s.weightKg ?? sug.weightKg ?? 0, lastSet?.weightKg) }
            if fields.contains(.distance) { return (s.distanceM ?? sug.distanceM ?? 0, lastSet?.distanceM) }
            if fields.contains(.seconds) { return (Double(s.seconds ?? sug.seconds ?? 0), best.map { Double($0) }) }
            return (Double(s.reps ?? sug.reps ?? 0), lastSet?.reps.map { Double($0) })
        }()
        let parts = [load.flatMap { CompactLoad.caption($0, value: value, unit: unit) },
                     ex.note.isEmpty ? nil : ex.note].compactMap { $0 }
        return HStack(spacing: 8) {
            if let load {
                CompactLoad(kind: load, value: value, last: last, unit: unit)
            }
            Text(parts.joined(separator: " · "))
                .font(.text(13).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button { store.addSet(ex.id) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.tallyInk)
                    .frame(width: 32, height: 32)
                    .raised(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Add a set")
        }
    }

    /// Time and distance: the value with − and + (the big numeral above opens the pad).
    private func stepperRow(_ exID: UUID, _ s: SetEntry, _ sug: SetEntry, _ k: FieldKind, unit: WeightUnit) -> some View {
        let label = fieldLabel(k, type: store.logType(ex: exID), unit: unit)
        let step = switch k {
        case .seconds: "15 s"
        case .distance: "0.1"
        case .reps: "1"
        case .weight: Fmt.number(unit.step)
        }
        return HStack(spacing: 8) {
            CapLabel(text: label)
            Text(fieldValue(k, s, sug, unit: unit))
                .font(.display(24, .bold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
            Spacer(minLength: 8)
            stepButton("minus", "Decrease \(label)") { store.padDone(); store.stepValue(exID, s.id, k, -1) }
            Text(step).font(.text(12, .semibold)).foregroundStyle(Color.tallyMuted)
            stepButton("plus", "Increase \(label)") { store.padDone(); store.stepValue(exID, s.id, k, 1) }
        }
    }

    private func stepButton(_ symbol: String, _ a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.tallyInk)
                .frame(width: 44, height: 44)
                .raised(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(a11y)
    }

    /// The hero numeral. Tap to type.
    /// With `splitFraction`, the fractional part (".5") is drawn small beside it, in a column
    /// whose width is always reserved, so the integer keeps one size while the value alternates
    /// between whole and half numbers (e.g. dragging the weight ruler). The integer is
    /// right-aligned in a box at least three digits wide, so crossing 100 doesn't move anything.
    private func numeral(_ ref: FieldRef, value: String, unit: String, size: CGFloat = 112,
                         inset: CGFloat = 24, expand: Bool = true, splitFraction: Bool = false,
                         showUnit: Bool = true) -> some View {
        let isActive = store.pad.focus == ref
        let typed = ref.kind == .seconds ? Int(store.pad.text).map { Fmt.clock(Double(($0 / 100) * 60 + $0 % 100)) } ?? "" : store.pad.text
        let shown = isActive ? (typed.isEmpty ? value : typed) : value
        let fill = isActive && store.pad.text.isEmpty ? AnyShapeStyle(Color.tallyMuted) : AnyShapeStyle(Dial.heroFill)
        let dot = splitFraction ? shown.firstIndex(of: ".") : nil
        let whole = dot.map { String(shown[..<$0]) } ?? shown
        let fraction = dot.map { String(shown[$0...]) } ?? ""
        let digits = splitFraction && whole.isEmpty ? "0" : whole
        let pad = splitFraction ? String(repeating: "0", count: max(0, 3 - digits.count)) : ""
        let fracSize = (size * 0.3).rounded()
        return Button { store.focusField(ref) } label: {
            HStack(alignment: splitFraction ? .lastTextBaseline : .firstTextBaseline, spacing: splitFraction ? 4 : 8) {
                // Pad to three digits with invisible zeros: one string, so 97 and 100 get the same
                // width and the same minimumScaleFactor shrink, and nothing moves crossing 100.
                Text("\(Text(pad).foregroundStyle(.clear))\(digits)")
                    .font(.display(size, .bold).monospacedDigit())
                    .tracking(-size * 0.05)
                    .foregroundStyle(fill)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.vertical, size > 100 ? -size * 0.12 : 0)
                if splitFraction {
                    VStack(alignment: .leading, spacing: 0) {
                        ZStack(alignment: .leading) {
                            Text(".5").hidden()
                            Text(fraction)
                        }
                        .font(.display(fracSize, .bold).monospacedDigit())
                        .tracking(-fracSize * 0.05)
                        .foregroundStyle(fill)
                        .lineLimit(1)
                        .fixedSize()
                        if showUnit {
                            Text(unit)
                                .font(.text(size > 60 ? 18 : 15, .semibold))
                                .foregroundStyle(Color.tallyMuted)
                        }
                    }
                    .layoutPriority(1)
                } else if showUnit {
                    Text(unit)
                        .font(.text(size > 60 ? 18 : 15, .semibold))
                        .foregroundStyle(Color.tallyMuted)
                        .layoutPriority(1)
                }
                if expand { Spacer(minLength: 0) }
            }
            .padding(.horizontal, inset)
            .overlay(alignment: .bottomLeading) {
                Capsule().fill(Color.tallyAccent).frame(width: 44, height: 3)
                    .padding(.leading, inset)
                    .opacity(isActive ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ref.kind == .weight ? "Weight" : unit), \(shown)")
        .accessibilityHint("Opens the number pad")
    }

    // MARK: Rest

    private func restPanel(_ ex: ExerciseEntry, in w: Workout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RestClock()
            newBestLine(ex)
                .frame(height: 28)
                .padding(.top, 8)
            Spacer(minLength: 16)
            RestTicks()
            RestControls()
                .padding(.top, 16)
            Spacer(minLength: 16)
            upNextBlock(ex, in: w)
        }
    }

    /// "UP NEXT · Set 3" with the weight, a small "× reps", the set number and the plates;
    /// the next exercise when this one is done; the finish preview after the last set.
    @ViewBuilder
    private func upNextBlock(_ ex: ExerciseEntry, in w: Workout) -> some View {
        let anchor = store.rest.anchor
        let anchorEx = w.exercises.first { e in e.sets.contains { $0.id == anchor } }
        let anchorIndex = anchorEx?.sets.firstIndex { $0.id == anchor }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                CapLabel(text: w.allSetsLogged ? "Workout" : "Up next")
                Spacer(minLength: 8)
                if let anchorEx, let anchorIndex {
                    Button { beginEdit(anchorEx.id, anchorIndex) } label: {
                        Text("Edit set \(anchorIndex + 1)")
                            .font(.text(13, .medium))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 24)
            if let i = ex.sets.firstIndex(where: { !$0.done }) {
                upNextSet(ex, index: i)
            } else if w.allSetsLogged {
                VStack(alignment: .leading, spacing: 4) {
                    Text("All \(w.plannedSetCount) sets logged")
                        .font(.display(28, .bold))
                        .tracking(-0.8)
                        .foregroundStyle(Color.tallyInk)
                    finishPreview(w)
                }
            } else if let next = nextExercise(after: ex, in: w) {
                let i = next.sets.firstIndex { !$0.done } ?? 0
                VStack(alignment: .leading, spacing: 4) {
                    Text(next.name)
                        .font(.display(28, .bold))
                        .tracking(-0.8)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("Set \(i + 1) of \(next.sets.count)")
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                }
            }
        }
    }

    private func upNextSet(_ ex: ExerciseEntry, index i: Int) -> some View {
        let sug = store.suggestion(ex.id, index: i)
        var s = ex.sets[i]
        if s.weightKg == nil { s.weightKg = sug.weightKg }
        if s.reps == nil { s.reps = sug.reps }
        if s.seconds == nil { s.seconds = sug.seconds }
        if s.distanceM == nil { s.distanceM = sug.distanceM }
        let type = store.logType(ex.name)
        let unit = store.settings.unit
        let load = LoadGraphic.kind(equipment: store.info(ex.name)?.equipment, type: type)
        let weighted = type.fields.contains(.weight)
        let kg = s.weightKg ?? 0
        let caption = weighted ? load.flatMap { CompactLoad.caption($0, value: kg, unit: unit) } : nil
        let sign = type == .weightedBodyweight ? "+" : type == .assistedBodyweight ? "\u{2212}" : ""
        let big = weighted ? sign + Fmt.number(unit.fromKg(kg)) : Lift.text(s, type, unit, compact: true)
        return HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(big)
                        .font(.display(40, .bold).monospacedDigit())
                        .tracking(-1.2)
                        .foregroundStyle(Color.tallyInk)
                    if weighted {
                        Text("\(unit.rawValue) × \(s.reps.map(String.init) ?? "–")")
                            .font(.text(15).monospacedDigit())
                            .foregroundStyle(Color.tallyMuted)
                    }
                    Groove(height: 28)
                        .padding(.horizontal, 12)
                    CapLabel(text: "Set")
                        .padding(.trailing, 2)
                    Text("\(i + 1)")
                        .font(.display(40, .bold).monospacedDigit())
                        .tracking(-1.2)
                        .foregroundStyle(Color.tallyInk)
                    Text("/\(ex.sets.count)")
                        .font(.display(18, .bold).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                if let caption {
                    Text(caption)
                        .font(.text(13).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if weighted, let load {
                CompactLoad(kind: load, value: kg, last: nil, unit: unit, scale: 0.6)
            }
        }
    }

    // MARK: Done states

    /// Every planned set is logged: the bar offers Finish workout, and Add on the left.
    private func allDonePanel(_ ex: ExerciseEntry, in w: Workout) -> some View {
        VStack(spacing: 0) {
            HStack {
                setChips(ex, selected: nil, trailing: false)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 16)
            VStack(spacing: 0) {
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(width: 72, height: 72)
                    .well(Circle())
                Text("All \(w.plannedSetCount) sets logged")
                    .font(.display(30, .bold))
                    .tracking(-0.9)
                    .foregroundStyle(Color.tallyInk)
                    .padding(.top, 16)
                finishPreview(w)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 16)
            Text("Need more? Add a set or an exercise first.")
                .font(.text(13))
                .foregroundStyle(Color.tallyMuted)
        }
    }

    /// This exercise is done, others are not.
    private func exerciseDonePanel(_ ex: ExerciseEntry, in w: Workout) -> some View {
        let next = nextExercise(after: ex, in: w)
        return VStack(spacing: 0) {
            HStack {
                setChips(ex, selected: nil, trailing: false)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 16)
            VStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(width: 64, height: 64)
                    .well(Circle())
                Text(ex.sets.isEmpty ? "No sets planned" : "All sets done")
                    .font(.display(24))
                    .foregroundStyle(Color.tallyInk)
                Text(next.map { "Up next: \($0.name)" } ?? "Add a set when you are ready.")
                    .font(.text(15))
                    .foregroundStyle(Color.tallyMuted)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 16)
            HStack {
                Spacer()
                noteAndRPE(ex, setID: nil)
            }
            .frame(height: 28)
        }
    }

    /// "52 min · 6,240 kg · ↑ 2 records": what Finish will save.
    private func finishPreview(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let volume = w.exercises.reduce(0.0) { $0 + Lift.volume($1.sets, store.logType($1.name)) }
        let recordCount = w.exercises.reduce(0) { $0 + records($1).ids.count }
        return TimelineView(.periodic(from: w.start, by: 30)) { ctx in
            let base = [Fmt.duration(ctx.date.timeIntervalSince(w.start)),
                        volume > 0 ? "\(Fmt.grouped(unit.fromKg(volume))) \(unit.rawValue)" : nil]
                .compactMap { $0 }.joined(separator: " · ")
            Group {
                if recordCount > 0 {
                    Text("\(base) · \(Text("↑").foregroundStyle(Color.tallyAccent)) \(Text("\(recordCount) \(recordCount == 1 ? "record" : "records")").font(.text(15, .semibold)).foregroundStyle(Color.tallyInk))")
                } else {
                    Text(base)
                }
            }
            .font(.text(15).monospacedDigit())
            .foregroundStyle(Color.tallyMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add your first exercise")
                .font(.display(34))
                .tracking(-1)
                .foregroundStyle(Color.tallyInk)
            Text("Pick a lift and Again will show one set at a time.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }

    // MARK: Records

    /// Sets logged in this workout that beat every earlier set of the exercise (history first,
    /// then earlier sets today), with the set each one beat. No records without any history.
    private func records(_ ex: ExerciseEntry) -> (ids: Set<UUID>, beaten: [UUID: SetEntry]) {
        let type = store.logType(ex.name)
        var best: (score: Double, set: SetEntry)?
        for session in store.sessions(ex.name) {
            for s in session.sets {
                if let v = Lift.score(s, type), v > (best?.score ?? -Double.infinity) { best = (v, s) }
            }
        }
        guard var b = best else { return ([], [:]) }
        var ids = Set<UUID>()
        var beaten: [UUID: SetEntry] = [:]
        for s in ex.sets where s.done {
            guard let v = Lift.score(s, type), v > b.score + 0.0001 else { continue }
            ids.insert(s.id)
            beaten[s.id] = b.set
            b = (v, s)
        }
        return (ids, beaten)
    }

    /// During rest after a record: "↑ New best · 95 × 8 beats 92.5 × 8".
    @ViewBuilder
    private func newBestLine(_ ex: ExerciseEntry) -> some View {
        let rec = records(ex)
        if let anchor = store.rest.anchor, rec.ids.contains(anchor),
           let set = ex.sets.first(where: { $0.id == anchor }), let old = rec.beaten[anchor] {
            let type = store.logType(ex.name)
            let unit = store.settings.unit
            Text("\(Text("↑").font(.text(13, .bold)).foregroundStyle(Color.tallyAccent)) \(Text("New best").font(.text(13, .semibold)).foregroundStyle(Color.tallyInk)) · \(liftText(set, type, unit)) beats \(liftText(old, type, unit))")
                .font(.text(13).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    // MARK: Bottom bar

    /// One bar on every state: raised secondary on the left, the primary on the right.
    @ViewBuilder
    private func bottomBar(_ ex: ExerciseEntry?, in w: Workout) -> some View {
        HStack(spacing: 10) {
            if let i = editIndex(ex) {
                SideButton(title: "Cancel", symbol: "xmark") { cancelEdit() }
                    .accessibilityLabel("Cancel editing")
                BigButton(title: "Save set \(i + 1)") { saveEdit() }
            } else if w.allSetsLogged {
                // After the last planned set (also during its rest): Finish, with Add on the left.
                addMenu(ex)
                BigButton(title: "Finish workout") { finish() }
            } else {
                SideButton(title: "End", symbol: "flag") { store.padDone(); showEnd = true }
                    .accessibilityLabel("End workout")
                if let ex {
                    if store.rest.isActive {
                        BigButton(title: "Skip rest", fill: .ink) { store.rest.skip() }
                    } else if let idx = heroIndex(ex) {
                        BigButton(title: "Log set \(idx + 1)") {
                            if store.logCurrentSet(ex.id) {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                        }
                    } else if let next = nextExercise(after: ex, in: w) {
                        BigButton(title: "Next: \(next.name)") { select(next.id) }
                    } else {
                        BigButton(title: "Add a set") { store.addSet(ex.id) }
                    }
                } else {
                    BigButton(title: "Add exercise") { showAddExercise = true }
                }
            }
        }
    }

    private func addMenu(_ ex: ExerciseEntry?) -> some View {
        Menu {
            if let ex {
                Button { store.addSet(ex.id) } label: { Label("Add a set to \(ex.name)", systemImage: "plus") }
            }
            Button { store.padDone(); showAddExercise = true } label: { Label("Add exercise", systemImage: "dumbbell") }
        } label: {
            SideButtonLabel(title: "Add", symbol: "plus")
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Add a set or exercise")
    }

    /// "Note" and "RPE" text buttons; they sit on the right of the REPS label row.
    private func noteAndRPE(_ ex: ExerciseEntry, setID currentID: UUID?) -> some View {
        let currentRPE = currentID.flatMap { store.set(ex.id, $0)?.rpe }
        return HStack(spacing: 16) {
            Button(ex.note.isEmpty ? "Note" : "Edit note") {
                draft = ex.note
                showNote = true
            }
            .buttonStyle(.plain)
            .frame(height: 44)
            .contentShape(Rectangle())
            Menu {
                ForEach(Self.rpeValues, id: \.self) { v in
                    Button {
                        if let id = currentID { store.updateSet(ex.id, id) { $0.rpe = v } }
                    } label: {
                        if currentRPE == v { Label("RPE \(Fmt.number(v))", systemImage: "checkmark") }
                        else { Text("RPE \(Fmt.number(v))") }
                    }
                }
                if currentRPE != nil {
                    Divider()
                    Button("Clear RPE", role: .destructive) {
                        if let id = currentID { store.updateSet(ex.id, id) { $0.rpe = nil } }
                    }
                }
            } label: {
                Text(currentRPE.map { "RPE \(Fmt.number($0))" } ?? "RPE")
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(currentID == nil)
            .opacity(currentID == nil ? 0.4 : 1)
        }
        .font(.text(13, .medium))
        .foregroundStyle(Color.tallyMuted)
        .lineLimit(1)
        .fixedSize()
    }

    #if DEBUG
    /// Launch arguments for screenshots. -demoLogged logs two sets of the first exercise (Squat),
    /// -demoRest also starts the rest timer, -demoPad opens the pad on set 3, -demoEditSet steps
    /// back to set 2, -demoAllDone logs every set (Finish workout), -demoEndSheet logs Squat and
    /// one set of the next exercise, adds Leg press and opens the End sheet.
    /// -demoExercise "<library name>" (with any of those) does the same on that exercise instead,
    /// adding it to the workout if needed, e.g. "Incline dumbbell press", "Leg press", "Lat pulldown".
    /// An exercise without history first gets three earlier sessions (Store.seedDemoHistory).
    private func demoSetup() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-exercises") { pickerPreselected = ["Leg press", "Lunge"]; showAddExercise = true }
        let modes = ["-demoLogged", "-demoRest", "-demoPad", "-demoAllDone", "-demoEndSheet", "-demoEditSet"]
        guard modes.contains(where: args.contains) else { return }
        // -demoAdd "A,B": add more exercises to the live workout (rail overflow, long names).
        if let i = args.firstIndex(of: "-demoAdd"), i + 1 < args.count, store.active != nil {
            let names = args[i + 1].split(separator: ",").map { String($0) }
            let have = Set(store.active?.exercises.map(\.name) ?? [])
            store.addExercises(names.filter { !have.contains($0) })
        }
        var target = store.active?.exercises.first
        if let i = args.firstIndex(of: "-demoExercise"), i + 1 < args.count {
            let name = args[i + 1]
            if let e = store.active?.exercises.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                target = e
            } else if store.active != nil {
                store.seedDemoHistory(name)
                store.addExercises([name])
                target = store.active?.exercises.last
            }
        }
        guard let ex = target, ex.sets.count >= 3 else { return }
        store.selectedExerciseID = ex.id
        store.rest.askedPermission = true
        // Sets 2 and 3 a little better than last time, so the screenshots show a record, the "more
        // than last time" line and the load drawing over last time's ghost: the next multiple of 5 kg
        // (the next bell, 4 kg up, for kettlebells; 5 kg less for assistance), 2 more reps, 15 s
        // longer or 200 m further.
        let last = store.lastSets(for: ex.name)
        let better: (inout SetEntry) -> Void
        switch store.logType(ex.name) {
        case .weightReps, .weightedBodyweight:
            let lastTop = last.compactMap(\.weightKg).max() ?? 0
            let bell = store.info(ex.name)?.equipment == .kettlebell
            let heavier = bell ? lastTop + 4 : (lastTop / 5).rounded(.down) * 5 + 5
            better = { if lastTop > 0 { $0.weightKg = heavier } }
        case .assistedBodyweight:
            let lastLow = last.compactMap(\.weightKg).min() ?? 0
            better = { if lastLow > 5 { $0.weightKg = (lastLow / 5).rounded(.up) * 5 - 5 } }
        case .reps:
            let top = last.compactMap(\.reps).max()
            better = { if let top { $0.reps = top + 2 } }
        case .duration:
            let top = last.compactMap(\.seconds).max()
            better = { if let top { $0.seconds = top + 15 } }
        case .distanceDuration:
            let top = last.compactMap(\.distanceM).max()
            let time = last.compactMap(\.seconds).max()
            better = { if let top { $0.distanceM = top + 200; $0.seconds = time } }
        }
        for s in ex.sets[1...2] where !s.done { store.updateSet(ex.id, s.id, better) }
        // Logs a set and backdates it, so "logged 13:58" reads like a real session.
        var minutesAgo = 12
        func log(_ exID: UUID, _ setID: UUID) {
            guard store.set(exID, setID)?.done == false else { return }
            store.toggleDone(exID, setID)
            let at = Date.now.addingTimeInterval(Double(-minutesAgo * 60))
            store.updateSet(exID, setID) { $0.loggedAt = at }
            minutesAgo = max(0, minutesAgo - 3)
        }
        if args.contains("-demoAllDone") {
            for e in store.active?.exercises ?? [] {
                for s in e.sets { log(e.id, s.id) }
            }
            store.updateSet(ex.id, ex.sets[1].id) { $0.rpe = 8 }
            return
        }
        if args.contains("-demoEndSheet") {
            for s in ex.sets { log(ex.id, s.id) }
            if let second = store.active?.exercises.dropFirst().first, let s = second.sets.first {
                log(second.id, s.id)
                if !(store.active?.exercises.contains { $0.name == "Leg press" } ?? true) {
                    store.addExercises(["Leg press"])
                }
                store.selectedExerciseID = second.id
            }
            showEnd = true
            return
        }
        for s in ex.sets.prefix(2) { log(ex.id, s.id) }
        store.updateSet(ex.id, ex.sets[1].id) { $0.rpe = 8 }
        if args.contains("-demoRest") {
            store.rest.start(seconds: store.settings.restSeconds, anchor: ex.sets[1].id)
        }
        if args.contains("-demoEditSet") {
            beginEdit(ex.id, 1)
        }
        if args.contains("-demoPad") {
            store.focusField(FieldRef(exID: ex.id, setID: ex.sets[2].id, kind: .weight))
            store.padKey("1"); store.padKey("0"); store.padKey("5")
        }
    }
    #endif
}

// MARK: Rest pieces

/// "REST … of 1:30" over the big countdown.
struct RestClock: View {
    @Environment(Store.self) private var store

    var body: some View {
        let rest = store.rest
        TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
            let remaining = rest.remaining(at: ctx.date)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    CapLabel(text: rest.isPaused ? "Paused" : "Rest", color: .tallyAccent)
                    Spacer(minLength: 8)
                    Text("of \(Fmt.clock(rest.total))")
                        .font(.text(13).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                }
                .frame(height: 24)
                Text(Fmt.clock(remaining))
                    .font(.display(136, .bold).monospacedDigit())
                    .tracking(-136 * 0.05)
                    .foregroundStyle(Dial.heroFill)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.vertical, -136 * 0.12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rest, \(Fmt.clock(remaining)) left of \(Fmt.clock(rest.total))")
        }
    }
}

/// A well of ticks that go out as the rest runs down.
struct RestTicks: View {
    @Environment(Store.self) private var store
    private let tickCount = 30

    var body: some View {
        let rest = store.rest
        TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
            let remaining = rest.remaining(at: ctx.date)
            let lit = Int((Double(tickCount) * (rest.total > 0 ? remaining / rest.total : 0)).rounded(.up))
            HStack(spacing: 0) {
                ForEach(0..<tickCount, id: \.self) { i in
                    let on = i < lit
                    Capsule()
                        .fill(on ? Color.tallyAccent : Color.tallyTickMinor)
                        .frame(width: 2.5, height: on ? 32 : 12)
                        .shadow(color: on ? Color.tallyAccent.opacity(0.5) : .clear, radius: 3)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 64)
            .padding(.horizontal, 16)
            .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityHidden(true)
        }
    }
}

/// −15 s, Pause / Resume, +15 s.
struct RestControls: View {
    @Environment(Store.self) private var store

    var body: some View {
        let rest = store.rest
        HStack(spacing: 8) {
            capsule("−15 s") { rest.adjust(by: -15) }.accessibilityLabel("Minus 15 seconds")
            capsule(rest.isPaused ? "Resume" : "Pause") { rest.togglePause() }
            capsule("+15 s") { rest.adjust(by: 15) }.accessibilityLabel("Plus 15 seconds")
        }
    }

    private func capsule(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.text(15, .semibold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .raised(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// Weight ruler: drag the tick tape under a fixed needle. Snaps to the plate step,
/// ticks a light haptic per step, keeps its momentum.
struct WeightRuler: View {
    let valueKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let onChange: (Double) -> Void
    @State private var pos: Int?

    private var step: Double { unit.step }
    private var count: Int { unit == .kg ? 201 : 201 }
    private func index(_ kg: Double) -> Int { min(count - 1, max(0, Int((unit.fromKg(kg) / step).rounded()))) }

    var body: some View {
        let lastIndex = lastKg.map(index)
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        tick(i, last: i == lastIndex).frame(width: 13, height: 80).id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - 6.5), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: 80)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                     .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .overlay { needle.allowsHitTesting(false) }
        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onAppear { pos = index(valueKg) }
        .onChange(of: pos) { _, p in
            guard let p, p != index(valueKg) else { return }
            onChange(unit.toKg(Double(p) * step))
        }
        .onChange(of: valueKg) { _, v in
            let i = index(v)
            if pos != i { withAnimation(.snappy) { pos = i } }
        }
        .sensoryFeedback(.selection, trigger: pos)
        .accessibilityElement()
        .accessibilityLabel("Weight")
        .accessibilityValue("\(Fmt.number(unit.fromKg(valueKg))) \(unit.rawValue)")
        .accessibilityAdjustableAction { dir in
            let i = index(valueKg) + (dir == .increment ? 1 : -1)
            if (0..<count).contains(i) { onChange(unit.toKg(Double(i) * step)) }
        }
    }

    private func tick(_ i: Int, last: Bool) -> some View {
        let major = i % 2 == 0
        return ZStack {
            Capsule()
                .fill(major ? Color.tallyTickMajor : Color.tallyTickMinor)
                .frame(width: major ? 2 : 1.5, height: major ? 26 : 14)
                .offset(y: major ? -10 : -4)
            if i % 4 == 0 {
                Text(Fmt.number(Double(i) * step))
                    .font(.text(11, .semibold).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .fixedSize()
                    .offset(y: 20)
            }
            if last {
                Circle().strokeBorder(Color.tallyMuted, lineWidth: 1.5)
                    .frame(width: 9, height: 9)
                    .offset(y: -30)
            }
        }
    }

    private var needle: some View {
        ZStack {
            Capsule().fill(Color.tallyAccent).frame(width: 2, height: 40).offset(y: -6)
            Triangle().fill(Color.tallyAccent).frame(width: 10, height: 6).offset(y: -29)
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// Horizontal reps picker: numbers fade with distance, the chosen one sits in a knob.
struct RepsPicker: View {
    let value: Int
    let onChange: (Int) -> Void
    @State private var pos: Int?
    private static let fade: [Double] = [0.8, 0.55, 0.32, 0.14]

    var body: some View {
        let sel = pos ?? value
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(1...60, id: \.self) { n in
                        let d = abs(n - sel)
                        Text("\(n)")
                            .font(.display(d == 0 ? 27 : 19, d == 0 ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(d == 0 ? Color.tallyOnKnob : Color.tallyInk.opacity(Self.fade[min(d - 1, 3)]))
                            .frame(width: 36, height: 64)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.snappy) { pos = n } }
                            .id(n)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - 18), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: 64)
        .background { Color.clear.frame(width: 52, height: 52).knob(Circle()) }
        .clipShape(Capsule())
        .well(Capsule())
        .onAppear { pos = max(1, min(60, value)) }
        .onChange(of: pos) { _, p in
            guard let p, p != value else { return }
            onChange(p)
        }
        .onChange(of: value) { _, v in
            if pos != v { withAnimation(.snappy) { pos = v } }
        }
        .sensoryFeedback(.selection, trigger: pos)
        .accessibilityElement()
        .accessibilityLabel("Reps")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { dir in
            let n = value + (dir == .increment ? 1 : -1)
            if (1...60).contains(n) { onChange(n) }
        }
    }
}
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Metal parts in the label sink 1 pt into a shallow well (Metal.swift).
            .offset(y: configuration.isPressed ? 1 : 0)
            .environment(\.metalPressed, configuration.isPressed)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
