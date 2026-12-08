import SwiftUI

/// The live workout screen (issue #28, option B): one list that scrolls through every exercise
/// and set. Logged sets are flat rows; sets still to do show last time's values, muted. Only the
/// current set opens into a compact instrument card (weight numeral and plates, ruler, reps), the
/// one metal surface in the list. Tap any set to make it current; tap a logged one to fix it.
/// Rest folds the card into a band under the header, so the whole workout stays in view for
/// planning. One bar for the thumb: End / Cancel / Add on the left; Log set, Skip rest, Save set
/// or Finish workout on the right.
struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var showAddExercise = false
    @State private var pickerPreselected: [String] = []
    @State private var showDiscard = false
    @State private var showRename = false
    @State private var showNote = false
    @State private var noteTarget: UUID?
    @State private var showReorder = false
    @State private var showEnd = false
    /// Run once the End sheet has gone (finish or discard), so two sheets never overlap.
    @State private var afterEnd: EndChoice?
    @State private var draft = ""
    /// The logged set being fixed, with its values from before the edit (for Cancel).
    @State private var editing: EditingSet?
    /// The set the user tapped to do next (else the exercise's first set left).
    @State private var picked: SetRef?
    /// The card opened during rest, to adjust the next set before it starts.
    @State private var peekDuringRest = false
    @State private var undo: UndoItem?
    @State private var confirmRemove: ExerciseEntry?
    @State private var history = LiveHistoryCache()
    @State private var scrollRequest: ScrollRequest?
    private static let rpeValues: [Double] = Array(stride(from: 10.0, through: 6.0, by: -0.5))
    /// The weight numeral in the card (~48 pt, design audit A11; was 88 pt full screen).
    private static let heroSize: CGFloat = 48
    /// After a log the next set settles in the upper third of the list.
    private static let logAnchor = UnitPoint(x: 0.5, y: 0.3)

    struct EditingSet: Equatable {
        var exID: UUID
        var setID: UUID
        var original: SetEntry
    }

    enum EndChoice { case finish, discard }

    struct ScrollRequest: Equatable {
        let id: AnyHashable
        let anchor: UnitPoint?
        let token = UUID()
    }

    /// What the list centres on, worked out once per redraw.
    private struct Focus {
        /// The set to do next: the card, or (during rest) the ringed row.
        var next: (ex: ExerciseEntry, index: Int)?
        /// The set drawn as the card.
        var expanded: UUID?
        /// Index of the logged set being fixed, in its exercise.
        var editIndex: Int?
    }

    var body: some View {
        let w = store.active ?? Workout(name: "", start: .now)
        let f = focus(w)
        VStack(spacing: 0) {
            header(w)
                .padding(.leading, 20)
                .padding(.trailing, 8)
                .padding(.top, 4)
            if store.rest.isActive {
                restBanner(w, next: f.next)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            list(w, f)
        }
        .dialBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.pad.focus != nil {
                NumberPad().transition(.move(edge: .bottom))
            } else {
                VStack(spacing: 8) {
                    if let u = undo {
                        UndoToast(item: u) { performUndo(u) }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    bottomBar(w, f)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .animation(.snappy(duration: 0.25), value: store.pad.focus != nil)
        .animation(.easeInOut(duration: 0.25), value: store.rest.isActive)
        .animation(.easeInOut(duration: 0.2), value: undo)
        .task(id: undo?.id) {
            guard let id = undo?.id else { return }
            try? await Task.sleep(for: .seconds(8))
            if undo?.id == id { undo = nil }
        }
        .onChange(of: store.rest.isActive) { _, active in
            if !active { peekDuringRest = false }
        }
        .sheet(isPresented: $showAddExercise) { ExercisePicker(preselected: pickerPreselected) { addExercises($0) } }
        .sheet(isPresented: $showReorder) { ReorderExercisesSheet() }
        .sheet(isPresented: $showEnd, onDismiss: {
            let choice = afterEnd
            afterEnd = nil
            switch choice {
            case .finish?: finish()
            case .discard?: editing = nil; picked = nil; store.discard()
            case nil: break
            }
        }) {
            EndWorkoutSheet(workout: w,
                            onKeepGoing: { showEnd = false },
                            onFinish: { guard afterEnd == nil else { return }; afterEnd = .finish; showEnd = false },
                            onDiscard: { guard afterEnd == nil else { return }; afterEnd = .discard; showEnd = false })
        }
        .confirmationDialog("Discard this workout?", isPresented: $showDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { editing = nil; picked = nil; store.discard() }
        } message: {
            Text("Everything logged in this workout will be lost.")
        }
        .confirmationDialog("Remove \(confirmRemove?.name ?? "exercise")?",
                            isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }),
                            titleVisibility: .visible, presenting: confirmRemove) { ex in
            Button("Remove exercise", role: .destructive) { removeExercise(ex.id) }
        } message: { ex in
            let n = ex.sets.filter(\.done).count
            Text("Its \(n) logged \(n == 1 ? "set goes" : "sets go") too. You can undo right after.")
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
                if let id = noteTarget {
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

    // MARK: Focus

    private func focus(_ w: Workout) -> Focus {
        var f = Focus()
        if let ex = focusExercise(w), let i = currentIndex(ex) { f.next = (ex, i) }
        if let e = editing, let ex = w.exercises.first(where: { $0.id == e.exID }),
           let i = ex.sets.firstIndex(where: { $0.id == e.setID }) {
            f.expanded = e.setID
            f.editIndex = i
        } else if let n = f.next, !store.rest.isActive || peekDuringRest {
            f.expanded = n.ex.sets[n.index].id
        }
        return f
    }

    /// The exercise being worked on: the selected one while it has sets left, else the one to
    /// do next (`Store.upNext`: A → B → A for supersets), else the first with sets left.
    private func focusExercise(_ w: Workout) -> ExerciseEntry? {
        let sel = store.currentExercise(in: w)
        if let sel, sel.sets.contains(where: { !$0.done }) { return sel }
        if let id = store.upNext(after: sel?.id, in: w), let e = w.exercises.first(where: { $0.id == id }) { return e }
        return w.exercises.first { $0.sets.contains { !$0.done } }
    }

    /// The set to do next in `ex`: the one the pad is on, else the one tapped, else the first left.
    private func currentIndex(_ ex: ExerciseEntry) -> Int? {
        if let f = store.pad.focus, f.exID == ex.id,
           let i = ex.sets.firstIndex(where: { $0.id == f.setID }), !ex.sets[i].done {
            return i
        }
        if let p = picked, p.exID == ex.id,
           let i = ex.sets.firstIndex(where: { $0.id == p.setID }), !ex.sets[i].done {
            return i
        }
        return ex.sets.firstIndex { !$0.done }
    }

    /// The set as the list shows it: its own values, else last time's same set, else the set
    /// above as shown (so a set added after planned ones repeats them). Logging saves these.
    private func shown(_ ex: ExerciseEntry, _ i: Int, last: [SetEntry]) -> SetEntry {
        var s = ex.sets[i]
        guard !s.done else { return s }
        var sug = LiveHistoryCache.suggestion(ex, index: i, last: last)
        if i > 0 {
            let above = shown(ex, i - 1, last: last)
            if sug.weightKg == nil { sug.weightKg = above.weightKg }
            if sug.reps == nil { sug.reps = above.reps }
            if sug.seconds == nil { sug.seconds = above.seconds }
            if sug.distanceM == nil { sug.distanceM = above.distanceM }
        }
        if s.weightKg == nil { s.weightKg = sug.weightKg }
        if s.reps == nil { s.reps = sug.reps }
        if s.seconds == nil { s.seconds = sug.seconds }
        if s.distanceM == nil { s.distanceM = sug.distanceM }
        return s
    }

    // MARK: Actions

    /// A tap on a set row: a logged set opens for editing (keeping changes made to another one
    /// so far); a set still to do becomes the current set, also during rest.
    private func tapSet(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let i = ex.sets.firstIndex(where: { $0.id == setID }) else { return }
        store.padDone()
        withAnimation(.snappy(duration: 0.25)) {
            if ex.sets[i].done {
                editing = EditingSet(exID: exID, setID: setID, original: ex.sets[i])
            } else {
                editing = nil
                picked = SetRef(exID: exID, setID: setID)
                store.selectedExerciseID = exID
                if store.rest.isActive { peekDuringRest = true }
            }
        }
        scrollRequest = ScrollRequest(id: setID, anchor: nil)
    }

    /// Logs a set, starts the rest, and moves on: the next set left in this exercise, else the
    /// next exercise (selected, so the bar on the other tabs names it too).
    private func log(_ exID: UUID, _ setID: UUID) {
        store.padDone()
        guard let ex0 = store.exercise(exID), let i0 = ex0.sets.firstIndex(where: { $0.id == setID }) else { return }
        // Log exactly what the row and card show.
        let v = shown(ex0, i0, last: history.entry(ex0.name, store: store).last)
        store.updateSet(exID, setID) { s in
            if s.weightKg == nil { s.weightKg = v.weightKg }
            if s.reps == nil { s.reps = v.reps }
            if s.seconds == nil { s.seconds = v.seconds }
            if s.distanceM == nil { s.distanceM = v.distanceM }
        }
        withAnimation(.snappy(duration: 0.25)) {
            guard store.toggleDone(exID, setID) else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if store.settings.restSeconds > 0 {
                store.rest.start(seconds: store.settings.restSeconds, anchor: setID)
            }
            peekDuringRest = false
            guard let ex = store.exercise(exID), let w = store.active else { return }
            let after = ex.sets.indices.first { $0 > i0 && !ex.sets[$0].done } ?? ex.sets.firstIndex { !$0.done }
            if let j = after {
                picked = SetRef(exID: exID, setID: ex.sets[j].id)
                store.selectedExerciseID = exID
                scrollRequest = ScrollRequest(id: ex.sets[j].id, anchor: Self.logAnchor)
            } else if let next = store.upNext(after: exID, in: w) {
                picked = nil
                store.selectedExerciseID = next
                scrollRequest = ScrollRequest(id: next, anchor: Self.logAnchor)
            } else {
                picked = nil
            }
        }
    }

    /// Keeps the changes and returns to the current set.
    private func saveEdit() {
        store.padDone()
        withAnimation(.snappy(duration: 0.25)) { editing = nil }
    }

    /// Puts the set back as it was logged and returns to the current set.
    private func cancelEdit() {
        store.padDone()
        if let e = editing { store.updateSet(e.exID, e.setID) { $0 = e.original } }
        withAnimation(.snappy(duration: 0.25)) { editing = nil }
    }

    private func finish() {
        editing = nil
        picked = nil
        store.finish()
    }

    /// New exercises go at the end. The exercise under way keeps the card; a new one takes it
    /// only when nothing else is left to do (an empty workout, or everything logged).
    private func addExercises(_ names: [String]) {
        guard !names.isEmpty else { return }
        let keep = store.active.flatMap(focusExercise)
        let before = store.active?.exercises.count ?? 0
        withAnimation(.snappy(duration: 0.25)) {
            store.addExercises(names)
            if let keep { store.selectedExerciseID = keep.id }
        }
        if let first = store.active?.exercises.dropFirst(before).first {
            scrollRequest = ScrollRequest(id: keep == nil ? first.id : "add", anchor: nil)
        }
    }

    private func exerciseAction(_ a: ExerciseAction, _ exID: UUID) {
        guard let ex = store.exercise(exID) else { return }
        switch a {
        case .addSet: withAnimation(.snappy(duration: 0.25)) { store.addSet(exID) }
        case .removeLastSet: if let s = ex.sets.last { removeSet(exID, s.id) }
        case .moveUp: withAnimation(.snappy(duration: 0.25)) { store.moveUp(exID) }
        case .moveDown: withAnimation(.snappy(duration: 0.25)) { store.moveDown(exID) }
        case .reorder: store.padDone(); showReorder = true
        case .note: noteTarget = exID; draft = ex.note; showNote = true
        case .remove: requestRemove(exID)
        }
    }

    /// Removing an exercise with logged sets asks first; every removal can be undone (#41).
    private func requestRemove(_ exID: UUID) {
        guard let ex = store.exercise(exID) else { return }
        if ex.sets.contains(where: \.done) { confirmRemove = ex } else { removeExercise(exID) }
    }

    private func removeExercise(_ exID: UUID) {
        guard let i = store.active?.exercises.firstIndex(where: { $0.id == exID }), let ex = store.exercise(exID) else { return }
        if editing?.exID == exID { editing = nil }
        withAnimation(.snappy(duration: 0.25)) {
            store.removeExercise(exID)
            undo = UndoItem(message: "Removed \(ex.name)", exercise: ex, index: i)
        }
    }

    private func removeSet(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let j = ex.sets.firstIndex(where: { $0.id == setID }) else { return }
        if editing?.setID == setID { editing = nil }
        withAnimation(.snappy(duration: 0.25)) {
            store.removeSet(exID, setID)
            undo = UndoItem(message: "Removed set \(j + 1) of \(ex.name)", exercise: ex, index: nil)
        }
    }

    private func performUndo(_ u: UndoItem) {
        withAnimation(.snappy(duration: 0.25)) {
            store.restoreExercise(u.exercise, at: u.index)
            undo = nil
        }
    }

    // MARK: Header

    private func header(_ w: Workout) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(w.name)
                        .font(.display(26, .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                    TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                        Text(Fmt.elapsed(ctx.date.timeIntervalSince(w.start)))
                            .font(.text(15).monospacedDigit())
                            .foregroundStyle(Color.tallyMuted)
                            .fixedSize()
                    }
                    .accessibilityLabel("Elapsed time")
                }
                Text(remainingLine(w))
                    .font(.text(13).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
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
                    .glass(Circle())
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Workout options")
        }
        .frame(minHeight: 52)
    }

    /// "9 sets left · 3 exercises · about 25 min". The estimate is the average gap between the
    /// sets logged so far times the sets left; it shows once two sets are logged.
    private func remainingLine(_ w: Workout) -> String {
        if w.exercises.isEmpty { return "No exercises yet" }
        let left = w.plannedSetCount - w.loggedSetCount
        if left == 0 { return w.plannedSetCount == 0 ? "No sets planned" : "All \(w.plannedSetCount) sets logged" }
        let exLeft = w.exercises.filter { $0.sets.contains { !$0.done } }.count
        var parts = ["\(left) \(left == 1 ? "set" : "sets") left",
                     "\(exLeft) \(exLeft == 1 ? "exercise" : "exercises")"]
        let times = w.exercises.flatMap { $0.sets.compactMap { $0.done ? $0.loggedAt : nil } }
        if times.count >= 2, let a = times.min(), let b = times.max(), b > a {
            let per = b.timeIntervalSince(a) / Double(times.count - 1)
            parts.append("about \(max(1, Int((per * Double(left) / 60).rounded(.up)))) min")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: List

    private func list(_ w: Workout, _ f: Focus) -> some View {
        let unit = store.settings.unit
        let currentID = f.next?.ex.id
        let nextID = store.upNext(after: currentID, in: w)
        let ringID: UUID? = f.expanded == nil ? f.next.map { $0.ex.sets[$0.index].id } : nil
        return ScrollViewReader { proxy in
            List {
                ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, ex in
                    exerciseRows(ex, i: i, count: w.exercises.count, f: f,
                                 current: ex.id == currentID, next: ex.id == nextID, ringID: ringID, unit: unit)
                }
                footer(w)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .contentMargins(.top, 4, for: .scrollContent)
            .onChange(of: scrollRequest) { _, r in
                guard let r else { return }
                // Wait for the card to open or fold (0.25 s) so the scroll sees its final height.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(280))
                    guard scrollRequest == r else { return }
                    withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(r.id, anchor: r.anchor) }
                }
            }
        }
    }

    @ViewBuilder
    private func exerciseRows(_ ex: ExerciseEntry, i: Int, count: Int, f: Focus, current: Bool, next: Bool,
                              ringID: UUID?, unit: WeightUnit) -> some View {
        let type = store.logType(ex.name)
        let h = history.entry(ex.name, store: store)
        // The PR tag hides while a set is being fixed (vermilion stays off while editing).
        let prs: Set<UUID> = editing == nil && ex.sets.contains(where: \.done)
            ? LiveHistoryCache.records(ex, best: h.best, type: type).ids : []
        let exID = ex.id
        ExerciseHeaderRow(m: ExerciseHeaderModel(name: ex.name, note: ex.note, done: ex.sets.filter(\.done).count,
                                                 total: ex.sets.count, symbol: EquipmentTile.symbol(store.info(ex.name)?.equipment),
                                                 current: current, next: next && !current,
                                                 first: i == 0, last: i == count - 1, canReorder: count > 1)) { a in
            exerciseAction(a, exID)
        }
        .equatable()
        .id(ex.id)
        .plainRow()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { requestRemove(exID) } label: { Label("Remove", systemImage: "trash") }
                .tint(.red)
        }
        ForEach(Array(ex.sets.enumerated()), id: \.element.id) { j, s in
            if s.id == f.expanded {
                setCard(ex, index: j, type: type, last: h.last, best: h.best, unit: unit)
                    .id(s.id)
                    .plainRow(vertical: 6)
            } else {
                let v = shown(ex, j, last: h.last)
                let text = Lift.text(v, type, unit)
                let pr = prs.contains(s.id)
                SetRow(m: SetRowModel(index: j, text: text, done: s.done, pr: pr, upNext: s.id == ringID,
                                      a11y: "\(ex.name), set \(j + 1), \(Lift.text(v, type, unit)), \(s.done ? "done" : "to do")\(pr ? ", record" : "")")) {
                    tapSet(exID, s.id)
                }
                .equatable()
                .id(s.id)
                .plainRow(vertical: 2)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button { removeSet(exID, s.id) } label: { Label("Delete", systemImage: "trash") }
                        .tint(.red)
                }
            }
        }
        AddSetRow { withAnimation(.snappy(duration: 0.25)) { store.addSet(exID) } }
            .accessibilityLabel("Add a set to \(ex.name)")
            .plainRow()
    }

    @ViewBuilder
    private func footer(_ w: Workout) -> some View {
        if w.exercises.isEmpty {
            emptyState.plainRow(vertical: 12)
        }
        if w.allSetsLogged {
            VStack(alignment: .leading, spacing: 4) {
                Text("All \(w.plannedSetCount) sets logged")
                    .font(.display(24, .bold))
                    .tracking(-0.7)
                    .foregroundStyle(Color.tallyInk)
                finishPreview(w)
            }
            .padding(.horizontal, 4)
            .plainRow(vertical: 16)
        }
        Button { store.padDone(); showAddExercise = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                Text("Add exercise").font(.text(16, .semibold))
            }
            .foregroundStyle(Color.tallyInk)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background {
                Capsule().strokeBorder(Color.tallyTickMinor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .contentShape(Capsule())
        }
        .buttonStyle(RowPressStyle())
        .id("add")
        .plainRow(vertical: 20)
        Color.clear.frame(height: 16).plainRow()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add your first exercise")
                .font(.display(34))
                .tracking(-1)
                .foregroundStyle(Color.tallyInk)
            Text("Pick a lift. Every set you plan shows up here, and the one you are on opens up.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    // MARK: Current set card

    /// The current set (or a logged set being fixed): set number and weight numeral with the
    /// plates, the change against last time, the ruler and the reps strip. The only metal in the list.
    private func setCard(_ ex: ExerciseEntry, index: Int, type: LogType, last: [SetEntry],
                         best: (score: Double, set: SetEntry)?, unit: WeightUnit) -> some View {
        let s = ex.sets[index]
        let sug = shown(ex, index, last: last)
        let fields = type.fields
        let lastSet = index < last.count && last[index].done ? last[index] : nil
        let key = "\(ex.id)-\(s.id)"
        let kg = s.weightKg ?? sug.weightKg
        let edit = editing.flatMap { $0.setID == s.id ? $0 : nil }
        let primary: FieldKind = fields.contains(.weight) ? .weight : fields[0]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if edit != nil { KnobTag(text: "EDITING") }
                CapLabel(text: "Set \(index + 1)")
                if let t = edit?.original.loggedAt {
                    Text("logged \(t.formatted(date: .omitted, time: .shortened))")
                        .font(.text(12))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                CapLabel(text: fieldLabel(primary, type: type, unit: unit))
            }
            .frame(height: 24)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    numeral(FieldRef(exID: ex.id, setID: s.id, kind: primary),
                            value: fieldValue(primary, s, sug, unit: unit), unit: unit.rawValue, size: Self.heroSize,
                            inset: 0, expand: false, splitFraction: primary == .weight, showUnit: primary == .weight)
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
                    .frame(minHeight: 18)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                loadBlock(ex, s, sug, type: type, unit: unit, lastSet: lastSet,
                          best: last.filter(\.done).compactMap(\.seconds).max())
                    .id(key)
            }
            .padding(.top, 2)
            if fields.contains(.weight) {
                WeightRuler(valueKg: kg ?? 0, lastKg: lastSet?.weightKg, unit: unit, height: 66) { v in
                    store.updateSet(ex.id, s.id) { $0.weightKg = v }
                }
                .id(key)
                .padding(.top, 10)
            } else if fields != [.reps] {
                VStack(spacing: 4) {
                    ForEach(fields, id: \.self) { k in stepperRow(ex.id, s, sug, k, unit: unit) }
                }
                .padding(.top, 8)
            }
            HStack(spacing: 0) {
                if fields.contains(.reps) { CapLabel(text: "Reps") }
                Spacer(minLength: 8)
                noteAndRPE(ex, setID: s.id)
            }
            .frame(height: 32)
            .padding(.top, 4)
            if fields.contains(.reps) {
                RepsPicker(value: s.reps ?? sug.reps ?? 8, height: 52) { r in
                    store.updateSet(ex.id, s.id) { $0.reps = r }
                }
                .id(key)
            }
        }
        .padding(16)
        .heroPlate()
    }

    /// The small load drawing over "25 + 20 / side" at the right of the numeral.
    @ViewBuilder
    private func loadBlock(_ ex: ExerciseEntry, _ s: SetEntry, _ sug: SetEntry, type: LogType,
                           unit: WeightUnit, lastSet: SetEntry?, best: Int?) -> some View {
        let fields = type.fields
        if let load = LoadGraphic.kind(equipment: store.info(ex.name)?.equipment, type: type) {
            let (value, last): (Double, Double?) = {
                if fields.contains(.weight) { return (s.weightKg ?? sug.weightKg ?? 0, lastSet?.weightKg) }
                if fields.contains(.distance) { return (s.distanceM ?? sug.distanceM ?? 0, lastSet?.distanceM) }
                if fields.contains(.seconds) { return (Double(s.seconds ?? sug.seconds ?? 0), best.map { Double($0) }) }
                return (Double(s.reps ?? sug.reps ?? 0), lastSet?.reps.map { Double($0) })
            }()
            VStack(alignment: .trailing, spacing: 2) {
                CompactLoad(kind: load, value: value, last: last, unit: unit, scale: 0.72)
                if let caption = CompactLoad.caption(load, value: value, unit: unit) {
                    Text(caption)
                        .font(.text(12).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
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

    /// Time and distance: the value with − and + (the numeral above opens the pad).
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

    /// The numeral. Tap to type.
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

    /// The band under the header while resting: what comes next, or the record just set.
    private func restBanner(_ w: Workout, next: (ex: ExerciseEntry, index: Int)?) -> some View {
        let unit = store.settings.unit
        var title = "All \(w.plannedSetCount) sets logged"
        var detail = "Finish when you are ready"
        if let n = next {
            let type = store.logType(n.ex.name)
            let h = history.entry(n.ex.name, store: store)
            title = n.ex.name
            detail = "Set \(n.index + 1) · \(liftText(shown(n.ex, n.index, last: h.last), type, unit))"
        }
        var newBest = false
        var label = "Next"
        if let anchor = store.rest.anchor,
           let ex = w.exercises.first(where: { e in e.sets.contains { $0.id == anchor } }),
           let set = ex.sets.first(where: { $0.id == anchor }) {
            let type = store.logType(ex.name)
            let rec = LiveHistoryCache.records(ex, best: history.entry(ex.name, store: store).best, type: type)
            if rec.ids.contains(anchor), let old = rec.beaten[anchor] {
                newBest = true
                label = "New best · \(liftText(set, type, unit))"
                detail = next.map { "Next: \($0.ex.name), set \($0.index + 1)" } ?? detail
                title = "beats \(liftText(old, type, unit))"
            }
        }
        return RestBanner(label: label, nextTitle: title, nextDetail: detail, newBest: newBest)
    }

    /// "52 min · 6,240 kg · ↑ 2 records": what Finish will save.
    private func finishPreview(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let volume = w.exercises.reduce(0.0) { $0 + Lift.volume($1.sets, store.logType($1.name)) }
        let recordCount = w.exercises.reduce(0) { n, e in
            n + LiveHistoryCache.records(e, best: history.entry(e.name, store: store).best, type: store.logType(e.name)).ids.count
        }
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

    // MARK: Bottom bar

    /// One bar on every state: raised secondary on the left, the primary on the right.
    @ViewBuilder
    private func bottomBar(_ w: Workout, _ f: Focus) -> some View {
        HStack(spacing: 10) {
            if let i = f.editIndex {
                SideButton(title: "Cancel", symbol: "xmark") { cancelEdit() }
                    .accessibilityLabel("Cancel editing")
                BigButton(title: "Save set \(i + 1)") { saveEdit() }
            } else if w.allSetsLogged {
                // After the last planned set (also during its rest): Finish, with Add on the left.
                addMenu(store.currentExercise(in: w))
                BigButton(title: "Finish workout") { finish() }
            } else {
                SideButton(title: "End", symbol: "flag") { store.padDone(); showEnd = true }
                    .accessibilityLabel("End workout")
                if let n = f.next {
                    if store.rest.isActive && !peekDuringRest {
                        BigButton(title: "Skip rest", fill: .ink) { store.rest.skip() }
                    } else {
                        BigButton(title: "Log set \(n.index + 1)") { log(n.ex.id, n.ex.sets[n.index].id) }
                            .accessibilityLabel("Log \(n.ex.name), set \(n.index + 1)")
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

    /// "Note" and "RPE" text buttons on the right of the REPS label row.
    private func noteAndRPE(_ ex: ExerciseEntry, setID currentID: UUID?) -> some View {
        let currentRPE = currentID.flatMap { store.set(ex.id, $0)?.rpe }
        return HStack(spacing: 16) {
            Button(ex.note.isEmpty ? "Note" : "Edit note") {
                noteTarget = ex.id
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
            editing = EditingSet(exID: ex.id, setID: ex.sets[1].id, original: store.set(ex.id, ex.sets[1].id) ?? ex.sets[1])
        }
        if args.contains("-demoPad") {
            store.focusField(FieldRef(exID: ex.id, setID: ex.sets[2].id, kind: .weight))
            store.padKey("1"); store.padKey("0"); store.padKey("5")
        }
    }
    #endif
}

private extension View {
    /// A list row with no separator, no background and the screen's 16 pt gutters.
    func plainRow(vertical: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: 16, bottom: vertical, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// Weight ruler: drag the tick tape under a fixed needle. Snaps to the plate step,
/// ticks a light haptic per step, keeps its momentum.
struct WeightRuler: View {
    let valueKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    /// 80 pt full size; 56 pt in the list card. Ticks and needle scale with it.
    var height: CGFloat = 80
    let onChange: (Double) -> Void
    @State private var pos: Int?

    private var k: CGFloat { height / 80 }
    private var step: Double { unit.step }
    private var count: Int { unit == .kg ? 201 : 201 }
    private func index(_ kg: Double) -> Int { min(count - 1, max(0, Int((unit.fromKg(kg) / step).rounded()))) }

    var body: some View {
        let lastIndex = lastKg.map(index)
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        tick(i, last: i == lastIndex).frame(width: 13, height: height).id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - 6.5), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: height)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                     .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .overlay { needle.allowsHitTesting(false) }
        .bezel(Capsule())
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
                .frame(width: major ? 1.5 : 1, height: (major ? 20 : 11) * k)
                .offset(y: (major ? 12 : 16.5) * k)
            if i % 4 == 0 {
                Text(Fmt.number(Double(i) * step))
                    .font(.text(11, .semibold).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .fixedSize()
                    .offset(y: -17 * k)
            }
            if last {
                Circle().strokeBorder(Color.tallyMuted, lineWidth: 1.5)
                    .frame(width: 7, height: 7)
                    .offset(y: -3 * k)
            }
        }
    }

    private var needle: some View {
        ZStack {
            Capsule().fill(Color.tallyAccent).frame(width: 2, height: 62 * k)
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
    /// 64 pt full size; 52 pt in the list card.
    var height: CGFloat = 64
    let onChange: (Int) -> Void
    @State private var pos: Int?
    private static let fade: [Double] = [0.85, 0.7, 0.5, 0.3]
    /// Centre-to-centre distance of the round keys.
    private static let pitch: CGFloat = 66

    var body: some View {
        let sel = pos ?? value
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(1...60, id: \.self) { n in
                        let d = abs(n - sel)
                        Text("\(n)")
                            .font(.display(d == 0 ? 24 : 20, d == 0 ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(d == 0 ? Color.tallyOnKnob : Color.tallyInk.opacity(Self.fade[min(d - 1, 3)]))
                            .frame(width: height - 8, height: height - 8)
                            .background { RepKey(selected: d == 0) }
                            .frame(width: Self.pitch, height: height)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.snappy) { pos = n } }
                            .id(n)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - Self.pitch / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: height)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                     .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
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
/// One round reps key: matte, or the raised cream key with a metal rim when chosen.
private struct RepKey: View {
    let selected: Bool

    var body: some View {
        if selected {
            Circle()
                .fill(LinearGradient(colors: [Dial.knobTop, Dial.knobBottom], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.45), radius: 4, y: 3)
                .overlay {
                    Circle().strokeBorder(
                        LinearGradient(stops: [.init(color: .white, location: 0),
                                               .init(color: Color(UIColor(hex: 0x8E8A84)), location: 0.55),
                                               .init(color: Color(UIColor(hex: 0xE8E4DD)), location: 1)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 2.5)
                }
        } else {
            Circle()
                .fill(LinearGradient(colors: [Color.tallyInk.opacity(0.13), Color.tallyInk.opacity(0.05)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    Circle().strokeBorder(LinearGradient(colors: [Color.tallyInk.opacity(0.22), Color.tallyInk.opacity(0.02)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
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
