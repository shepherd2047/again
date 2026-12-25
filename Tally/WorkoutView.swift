import SwiftUI

/// The live workout (design W01-W12, R01-R08): the title, then every exercise with its
/// sets. The circle logs a set and starts the rest; the numbers open "Edit set" on the field you tapped.
/// The next set to do is apricot. Rest runs in a bar at the bottom.
struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var showAddExercise = false
    @State private var pickerPreselected: [String] = []
    @State private var editing: SetEditTarget?
    @State private var undo: UndoItem?
    @State private var history = LiveHistoryCache()
    @State private var scrollRequest: ScrollRequest?
    /// The page the bottom sheet opens on, and what it asked for (done once it has gone).
    @State private var panel: PanelStart?
    @State private var panelResult: PanelResult?

    struct PanelStart: Identifiable {
        let id = UUID()
        let page: WorkoutPanel
    }

    struct ScrollRequest: Equatable {
        let id: AnyHashable
        var anchor: UnitPoint? = nil
        let token = UUID()
    }

    /// Where things are on screen. A class: noting a frame must not redraw the list.
    private final class Frames {
        var rows: [UUID: CGRect] = [:]
        /// The part of the list between the header and the bars at the bottom.
        var list: CGRect = .zero
        /// Top of the bars at the bottom.
        var barTop: CGFloat = .infinity
    }
    @State private var frames = Frames()

    var body: some View {
        let w = store.active ?? Workout(name: "", start: .now)
        VStack(spacing: 0) {
            nav(w).padding(.horizontal, Page.margin)
            list(w)
        }
        .dialBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                if let u = undo {
                    UndoToast(item: u) { performUndo(u) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if store.rest.isActive {
                    RestBar().transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, Page.margin)
            .padding(.vertical, undo != nil || store.rest.isActive ? 6 : 0)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { frames.barTop = $0 }
            .background(Dial.bgBottom.ignoresSafeArea(edges: .bottom))
            // Clear, and part of the inset: the list scrolls under it, and `showNext` stops above it.
            .padding(.top, 16)
        }
        .animation(.easeInOut(duration: 0.25), value: store.rest.isActive)
        .animation(.easeInOut(duration: 0.2), value: undo)
        .task(id: undo?.id) {
            guard let id = undo?.id else { return }
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 60 : 5))
            if undo?.id == id { undo = nil }
        }
        // The bars at the bottom just grew: once they stand, the next set must still be in sight.
        .onChange(of: [store.rest.isActive, undo != nil]) { _, bars in
            guard bars.contains(true) else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                showNext()
            }
        }
        .task {
            // Back from another tab or a restart, once the list has its place.
            try? await Task.sleep(for: .milliseconds(400))
            showNext()
        }
        .sheet(item: $editing) { editor($0).id($0.id) }
        .sheet(item: $panel, onDismiss: {
            if let r = panelResult { panelResult = nil; finishPanel(r) }
        }) { start in
            WorkoutPanelSheet(page: start.page, value: value, next: nextSet(w)?.setID) { panelResult = $0 }
                .id(start.id)
        }
        .sheet(isPresented: $showAddExercise) { ExercisePicker(preselected: pickerPreselected) { addExercises($0) } }
        #if DEBUG
        .task { await demoSetup() }
        #endif
    }

    // MARK: What comes next

    private func nextSet(_ w: Workout) -> SetRef? { store.nextSet(in: w) }

    /// Brings the next set into sight, 16 pt clear of the bars. Leaves the list alone when the
    /// whole row can be seen already.
    private func showNext() {
        guard let w = store.active, let n = nextSet(w), frames.list.height > 0 else { return }
        let bottom = min(frames.list.maxY, frames.barTop)
        if let row = frames.rows[n.setID], row.minY >= frames.list.minY - 1, row.maxY <= bottom + 1 { return }
        // A List only knows whole anchors; the clear strip over the bars gives the 16 pt.
        scrollRequest = ScrollRequest(id: n.setID, anchor: .bottom)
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

    /// The circle: logs a set still to do. On a logged one it opens "Edit set" to correct it;
    /// a second tap never logs twice or takes the set back.
    private func tapCircle(_ exID: UUID, _ setID: UUID) {
        if store.set(exID, setID)?.done == true {
            let field = store.logType(ex: exID).fields.last ?? .reps
            editing = SetEditTarget(exID: exID, setID: setID, field: field).unless(open: editing)
        } else {
            log(exID, setID)
        }
    }

    /// Logs a set as its row shows it, starts the rest, and moves on: the next set left in this
    /// exercise, else the next exercise. A set with no reps (or time) opens for editing instead.
    private func log(_ exID: UUID, _ setID: UUID) {
        guard let ex0 = store.exercise(exID), let i0 = ex0.sets.firstIndex(where: { $0.id == setID }) else { return }
        let type = store.logType(ex0.name)
        let v = shown(ex0, i0, last: history.entry(ex0.name, store: store).last)
        if let missing = Lift.missingField(v, type) {
            editing = SetEditTarget(exID: exID, setID: setID, field: missing).unless(open: editing)
            return
        }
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
            guard let ex = store.exercise(exID), let w = store.active else { return }
            let after = ex.sets.indices.first { $0 > i0 && ex.sets[$0].isToDo } ?? ex.sets.firstIndex(where: \.isToDo)
            if let j = after {
                store.pickedSet = SetRef(exID: exID, setID: ex.sets[j].id)
                store.selectedExerciseID = exID
            } else {
                store.pickedSet = nil
                if let next = store.upNext(after: exID, in: w) { store.selectedExerciseID = next }
            }
        }
        // After the bar at the bottom has come up.
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            showNext()
        }
        // On disk at once: a set just logged must survive the app being killed.
        store.flushSave(wait: false)
    }

    @ViewBuilder
    private func editor(_ t: SetEditTarget) -> some View {
        if let ex = store.exercise(t.exID), let i = ex.sets.firstIndex(where: { $0.id == t.setID }) {
            let unit = store.settings.unit
            let type = store.logType(ex.name)
            let last = history.entry(ex.name, store: store).last
            let lastSet = i < last.count && last[i].done ? last[i] : nil
            EditSetSheet(title: "\(ex.name) · Set \(i + 1) of \(ex.sets.count)",
                         draft: SetDraft(shown(ex, i, last: last), type: type, unit: unit),
                         lastTime: lastSet.map { "Last time · \(Lift.text($0, type, unit))" },
                         load: type.usesWeight ? LoadGraphic.kind(equipment: store.info(ex.name)?.equipment, type: type)
                             .map { ($0, lastSet?.weightKg) } : nil,
                         firstField: t.field) { d in
                // Values only: a logged set stays logged, one to do stays to do, and the rest runs on.
                store.updateSet(t.exID, t.setID) { d.apply(to: &$0) }
                store.flushSave(wait: false)
            }
        }
    }

    /// New exercises go at the end. The exercise under way keeps the card; a new one takes it
    /// only when nothing else is left to do (an empty workout, or everything logged).
    private func addExercises(_ names: [String]) {
        guard !names.isEmpty else { return }
        let keep = store.active.flatMap(store.focusExercise)
        let before = store.active?.exercises.count ?? 0
        withAnimation(.snappy(duration: 0.25)) {
            store.addExercises(names)
            if let keep { store.selectedExerciseID = keep.id }
        }
        if let first = store.active?.exercises.dropFirst(before).first {
            scrollRequest = ScrollRequest(id: keep == nil ? first.id : "add")
        }
    }

    private func open(_ page: WorkoutPanel) { panel = PanelStart(page: page) }

    private func finishPanel(_ r: PanelResult) {
        switch r {
        case .editSet(let r): editing = SetEditTarget(exID: r.exID, setID: r.setID, field: store.logType(ex: r.exID).fields.first ?? .reps)
        case .reopen(let r): reopen(r.exID, r.setID)
        case .deleteSet(let r): removeSet(r.exID, r.setID)
        case .removeExercise(let id): removeExercise(id)
        case .discard: store.ending = .discard
        case .addedSet: showNext()
        }
    }

    /// "95 lb × 8": the set as its row shows it.
    private func value(_ r: SetRef) -> String {
        guard let ex = store.exercise(r.exID), let i = ex.sets.firstIndex(where: { $0.id == r.setID }) else { return "" }
        let v = shown(ex, i, last: history.entry(ex.name, store: store).last)
        return SetPart.parts(v, store.logType(ex.name), store.settings.unit).map(\.text).joined()
    }

    private func removeExercise(_ exID: UUID) {
        guard let i = store.active?.exercises.firstIndex(where: { $0.id == exID }), let ex = store.exercise(exID) else { return }
        let stopped = ex.sets.lazy.compactMap { store.rest.saved(for: $0.id) }.first
        withAnimation(.snappy(duration: 0.25)) {
            store.removeExercise(exID)
            undo = UndoItem(message: "\(ex.name) removed", exercise: ex, index: i, rest: stopped)
        }
    }

    private func removeSet(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let j = ex.sets.firstIndex(where: { $0.id == setID }) else { return }
        let stopped = store.rest.saved(for: setID)
        withAnimation(.snappy(duration: 0.25)) {
            store.removeSet(exID, setID)
            undo = UndoItem(message: "Set removed", exercise: ex, index: nil,
                            removedSet: ex.sets[j], setIndex: j, rest: stopped)
        }
    }

    /// Takes the check back: the set keeps its values and becomes the one to do (R06).
    private func reopen(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let s = store.set(exID, setID), s.done else { return }
        let stopped = store.rest.saved(for: setID)
        withAnimation(.snappy(duration: 0.25)) {
            store.markIncomplete(exID, setID)
            store.pickedSet = SetRef(exID: exID, setID: setID)
            store.selectedExerciseID = exID
            undo = UndoItem(message: "Set marked incomplete", exercise: ex, index: nil, reopened: s, rest: stopped)
        }
        store.flushSave(wait: false)
    }

    private func performUndo(_ u: UndoItem) {
        withAnimation(.snappy(duration: 0.25)) {
            if let s = u.reopened {
                store.markLogged(u.exercise.id, again: s)
                store.pickedSet = nil
            } else if let s = u.removedSet, let j = u.setIndex {
                store.restoreSet(s, at: j, in: u.exercise)
            } else {
                store.restoreExercise(u.exercise, at: u.index)
            }
            store.rest.restore(u.rest)
            undo = nil
        }
        store.flushSave(wait: false)
    }

    // MARK: Header

    private func nav(_ w: Workout) -> some View {
        HStack(spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.25)) { store.workoutMinimized = true } } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 19, height: 48)
                    .padding(.trailing, 25)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Minimise workout")
            Spacer(minLength: 0)
            TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                Text(Fmt.elapsed(ctx.date.timeIntervalSince(w.start)))
                    .font(.display(17, .bold).monospacedDigit())
                    .foregroundStyle(Color.tallyInk)
            }
            .accessibilityLabel("Elapsed time")
            Spacer(minLength: 0)
            Button { store.ending = .finish } label: {
                Text("Finish").font(.strong(17)).frame(minHeight: 48).contentShape(Rectangle())
            }
            .accessibilityHint("Shows what will be saved")
        }
        .buttonStyle(RowPressStyle())
        .foregroundStyle(Color.tallyAccent)
        .frame(minHeight: 48)
    }

    private func titleRow(_ w: Workout) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(w.name)
                .font(.display(34, .bold))
                .tracking(-1)
                .foregroundStyle(Color.tallyInk)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { open(.workout) } label: { MoreDots().padding(.vertical, -2) }
                .buttonStyle(RowPressStyle())
                .accessibilityLabel("Workout options")
        }
        .frame(minHeight: 40)
        .padding(.top, 12)
        .padding(.bottom, 20)
    }

    // MARK: List

    private func list(_ w: Workout) -> some View {
        let next = nextSet(w)
        return ScrollViewReader { proxy in
            List {
                titleRow(w).plainRow()
                ForEach(rows(w)) { row($0, next: next?.setID) }
                footer(w)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .onChange(of: scrollRequest) { _, r in
                guard let r else { return }
                withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(r.id, anchor: r.anchor) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.list = $0 }
        }
    }

    /// One line of the list. Flat, not sets nested in exercises: `scrollTo` finds only the ids of
    /// the outermost ForEach, and it has to find a set.
    private struct Row: Identifiable {
        enum Kind { case header, set(Int, records: Set<UUID>), add }
        let id: AnyHashable
        let kind: Kind
        let ex: ExerciseEntry
    }

    private func rows(_ w: Workout) -> [Row] {
        var out: [Row] = []
        for ex in w.exercises {
            let h = history.entry(ex.name, store: store)
            let prs: Set<UUID> = ex.sets.contains(where: \.done)
                ? LiveHistoryCache.records(ex, prior: h.prior, type: store.logType(ex.name)).ids : []
            out.append(Row(id: ex.id, kind: .header, ex: ex))
            for j in ex.sets.indices { out.append(Row(id: ex.sets[j].id, kind: .set(j, records: prs), ex: ex)) }
            out.append(Row(id: "add \(ex.id)", kind: .add, ex: ex))
        }
        return out
    }

    @ViewBuilder
    private func row(_ r: Row, next: UUID?) -> some View {
        let ex = r.ex
        let exID = ex.id
        switch r.kind {
        case .header:
            ExerciseHeaderRow(m: ExerciseHeaderModel(name: ex.name, note: ex.note)) { open(.exercise(exID)) }
            .equatable()
            .padding(.top, 20)
            .plainRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { open(.removeExercise(exID)) } label: { Label("Remove", systemImage: "trash") }
                    .tint(.tallyError)
            }
        case .set(let j, let records):
            if ex.sets[j].skipped == true, !ex.sets[j].done {
                SkippedSetRow(number: j + 1) {
                    withAnimation(.snappy(duration: 0.25)) { store.setSkipped(exID, ex.sets[j].id, false) }
                }
                .onLongPressGesture { open(.set(SetRef(exID: exID, setID: ex.sets[j].id))) }
                .plainRow()
            } else {
                setRow(ex, j, records: records, next: next)
            }
        case .add:
            AddSetRow { withAnimation(.snappy(duration: 0.25)) { store.addSet(exID) } }
                .accessibilityLabel("Add a set to \(ex.name)")
                .plainRow()
        }
    }

    private func setRow(_ ex: ExerciseEntry, _ j: Int, records: Set<UUID>, next: UUID?) -> some View {
        let unit = store.settings.unit
        let type = store.logType(ex.name)
        let last = history.entry(ex.name, store: store).last
        let exID = ex.id
        let s = ex.sets[j]
        let v = shown(ex, j, last: last)
        let lastSet = j < last.count && last[j].done ? last[j] : nil
        let pr = records.contains(s.id)
        return SetRow(m: SetRowModel(parts: SetPart.parts(v, type, unit),
                                     last: lastSet.map { Lift.text($0, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ") } ?? "—",
                                     done: s.done, current: s.id == next, pr: pr, rpe: s.rpe,
                                     a11y: "\(ex.name), set \(j + 1), \(Lift.text(v, type, unit)), \(s.done ? "done" : "to do")\(pr ? ", record" : "")"),
                      onCircle: { tapCircle(exID, s.id) },
                      onField: { editing = SetEditTarget(exID: exID, setID: s.id, field: $0).unless(open: editing) })
            .equatable()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.rows[s.id] = $0 }
            .onDisappear { frames.rows[s.id] = nil }
            // Over the row's own buttons: held anywhere, the row opens its menu; a tap still reaches them.
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in open(.set(SetRef(exID: exID, setID: s.id))) })
            .accessibilityAction(named: "More for set \(j + 1)") { open(.set(SetRef(exID: exID, setID: s.id))) }
            .plainRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                // A logged set is asked about; one to do just goes, with Undo.
                Button { if s.done { open(.deleteSet(SetRef(exID: exID, setID: s.id))) } else { removeSet(exID, s.id) } } label: { Label("Delete", systemImage: "trash") }
                    .tint(.tallyError)
            }
    }

    @ViewBuilder
    private func footer(_ w: Workout) -> some View {
        if w.exercises.isEmpty {
            Text("Choose your first exercise to start logging sets.")
                .font(.text(17))
                .foregroundStyle(Color.tallyMuted)
                .frame(minHeight: 24)
                .padding(.top, 8)
                .plainRow()
        }
        if w.nothingLeft {
            VStack(alignment: .leading, spacing: 4) {
                Text(w.allSetsLogged ? "All \(w.plannedSetCount) sets logged" : "\(w.loggedSetCount) of \(w.plannedSetCount) sets logged")
                    .font(.display(21, .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Color.tallyInk)
                finishPreview(w)
                BigButton(title: "Finish workout") { store.ending = .finish }.padding(.top, 12)
            }
            .padding(.top, 20)
            .plainRow()
        }
        BigButton(title: "+ Add exercises", fill: w.exercises.isEmpty ? .accent : .ink) { showAddExercise = true }
            .accessibilityLabel("Add exercises")
            .id("add")
            .padding(.top, w.exercises.isEmpty ? 14 : 10)
            .plainRow()
    }

    /// "52 min · 6,240 kg · ↑ 2 records": what Finish will save.
    private func finishPreview(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let volume = w.exercises.reduce(0.0) { $0 + Lift.volume($1.sets, store.logType($1.name)) }
        let recordCount = w.exercises.reduce(0) { n, e in
            n + LiveHistoryCache.records(e, prior: history.entry(e.name, store: store).prior, type: store.logType(e.name)).ids.count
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

    #if DEBUG
    /// Launch arguments for screenshots. -demoLogged logs two sets of the first exercise (Squat),
    /// -demoRest also starts the rest timer, -demoPad edits set 3's weight, -demoEditSet
    /// the logged set 2's reps, -demoAllDone logs every set (Finish workout), -demoEndSheet logs Squat and
    /// one set of the next exercise, adds Leg press and opens the End sheet.
    /// -demoExercise "<library name>" (with any of those) does the same on that exercise instead,
    /// adding it to the workout if needed, e.g. "Incline dumbbell press", "Leg press", "Lat pulldown".
    /// An exercise without history first gets three earlier sessions (Store.seedDemoHistory).
    private func demoSetup() async {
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
            store.ending = .finish
            return
        }
        for s in ex.sets.prefix(2) { log(ex.id, s.id) }
        store.updateSet(ex.id, ex.sets[1].id) { $0.rpe = 8 }
        if args.contains("-demoRest") {
            store.rest.start(seconds: store.settings.restSeconds, anchor: ex.sets[1].id)
        }
        // A sheet asked for before the screen is up is dropped.
        try? await Task.sleep(for: .seconds(1))
        if args.contains("-demoEditSet") {
            editing = SetEditTarget(exID: ex.id, setID: ex.sets[1].id, field: .reps)
        }
        if args.contains("-demoPad") {
            editing = SetEditTarget(exID: ex.id, setID: ex.sets[2].id, field: .weight)
        }
    }
    #endif
}

@MainActor private extension View {
    /// A list row with no separator, no background and the screen's 22 pt margins.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: Page.margin, bottom: 0, trailing: Page.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
