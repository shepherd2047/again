import SwiftUI

/// The live workout (design W01-W12, R01-R08): the title, then every exercise with its
/// sets. The set to do is opened in the list (InlinePanelView): changed and logged in place.
/// The circle on any other row logs it too; a tap opens that row.
struct WorkoutView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var showAddExercise = false
    @State private var pickerPreselected: [String] = []
    /// The set opened in the list, and the screen's part of its panel.
    @State private var session: LiveSetSession?
    @State private var ui = PanelUI()
    @Environment(\.scenePhase) private var scenePhase
    /// Why Finish or Discard did not go ahead.
    @State private var refused: String?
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
        /// The rest row, nil when the list has let go of it.
        var rest: CGRect?
    }
    @State private var frames = Frames()
    /// The controls under the rest row.
    @State private var restOpen = false
    /// The rest row is out of sight: the clock at the top says the rest.
    @State private var restAway = false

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
                    UndoToast(item: u, undo: { performUndo(u) }) { undo = nil }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, Page.margin)
            .padding(.vertical, undo != nil ? 6 : 0)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { frames.barTop = $0; checkRest() }
            .background(Dial.bgBottom.ignoresSafeArea(edges: .bottom))
            // Clear, and part of the inset: the list scrolls under it, and `showNext` stops above it.
            .padding(.top, 16)
        }
        .animation(.easeInOut(duration: 0.2), value: undo)
        .onChange(of: store.renamed) { if let r = store.renamed { undo?.follow(r) } }
        .task(id: undo?.id) {
            if let u = undo, await UndoBar.timeUp(u.message), undo?.id == u.id { undo = nil }
        }
        .task {
            if session == nil {
                let new = LiveSetSession(store: store, history: history)
                new.sync()
                session = new
            }
            // Just started, or back after a restart, once the list has its place. Coming back from a tab keeps
            // the list as it was left (RootView keeps this screen).
            try? await Task.sleep(for: .milliseconds(400))
            showNext()
        }
        .onChange(of: restOwner) { restOpen = false }
        // A row the list never laid out is out of sight.
        .task(id: restOwner) {
            guard restOwner != nil else { restAway = false; return }
            try? await Task.sleep(for: .milliseconds(700))
            if Task.isCancelled { return }
            if frames.rest == nil { restAway = true } else { checkRest() }
        }
        .onChange(of: store.active) { session?.sync() }
        .onChange(of: store.active.flatMap(nextSet)) { session?.sync() }
        .onChange(of: store.settings.unit) { session?.sync() }
        .onChange(of: session?.opened?.ref) { ui.follow(session?.opened?.ref) }
        .onChange(of: scenePhase) { if scenePhase != .active { session?.background() } }
        .onDisappear { session?.background() }
        .sheet(item: $panel, onDismiss: {
            if let r = panelResult { panelResult = nil; finishPanel(r) }
        }) { start in
            WorkoutPanelSheet(page: start.page, value: value, next: nextSet(w)?.setID) { panelResult = $0 }
                .id(start.id)
        }
        .alert(refused ?? "", isPresented: Binding(get: { refused != nil }, set: { if !$0 { refused = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .sheet(isPresented: $showAddExercise) { ExercisePicker(preselected: pickerPreselected) { addExercises($0) } }
        #if DEBUG
        .task { await demoSetup() }
        #endif
    }

    // MARK: What comes next

    private func nextSet(_ w: Workout) -> SetRef? { store.nextSet(in: w) }

    /// The set the rest row stands under.
    private var restOwner: UUID? { store.showsRest ? store.rest.anchor ?? store.rest.overAnchor : nil }

    /// Out once all of the row has left the list, back once all of it is in, so an edge changes nothing.
    private func checkRest() {
        guard let row = frames.rest, frames.list.height > 0 else { return }
        let bottom = min(frames.list.maxY, frames.barTop)
        if row.maxY <= frames.list.minY + 2 || row.minY >= bottom - 2 {
            restAway = true
        } else if row.minY >= frames.list.minY - 4 && row.maxY <= bottom + 4 {
            restAway = false
        }
    }

    /// Brings the next set into sight, 16 pt clear of the bars. Leaves the list alone when the
    /// whole row can be seen already.
    private func showNext() {
        guard let w = store.active, let n = nextSet(w), frames.list.height > 0 else { return }
        let bottom = min(frames.list.maxY, frames.barTop)
        if let row = frames.rows[n.setID], row.minY >= frames.list.minY - 1, row.maxY <= bottom + 1 { return }
        // A List only knows whole anchors; the clear strip over the bars gives the 16 pt.
        scrollRequest = ScrollRequest(id: n.setID, anchor: .bottom)
    }

    /// A change that may bring up a bar at the bottom. The list then moves only to keep a next set that was
    /// in sight clear of the bar; never while the user is elsewhere. Logging moves it through `follow`.
    private func change(_ body: () -> Void) {
        let before = store.active.flatMap(nextSet)
        withAnimation(.snappy(duration: 0.25), body)
        // The frames are still those from before the change.
        guard let next = store.active.flatMap(nextSet), next == before, inSight(next.setID) else { return }
        Task {
            // After the bar has come up.
            try? await Task.sleep(for: .milliseconds(320))
            showNext()
        }
    }

    private func inSight(_ setID: UUID) -> Bool {
        guard let row = frames.rows[setID] else { return false }
        return row.midY > frames.list.minY && row.midY < min(frames.list.maxY, frames.barTop)
    }

    private func shown(_ ex: ExerciseEntry, _ i: Int, last: [SetEntry]) -> SetEntry { LiveHistoryCache.shown(ex, i, last: last) }

    // MARK: Actions

    /// The circle: logs a set still to do. On a logged one it opens the panel to correct it; a second
    /// tap never logs twice or takes the set back.
    private func tapCircle(_ ref: SetRef) {
        if store.set(ref.exID, ref.setID)?.done == true {
            openSet(ref)
        } else {
            logging(at: nil) { session?.logRow(ref) ?? .ignored }
        }
    }

    /// Logs, and keeps the panel where the finger is.
    private func logging(at anchor: CGFloat?, _ log: () -> LiveSetSession.LogResult) {
        let had = session?.opened?.ref.setID
        let top = anchor ?? had.map { _ in ui.scroller.frame.minY }
        guard log() == .logged else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        ui.reset()
        follow(top)
        if let ref = session?.opened?.ref, let ex = store.exercise(ref.exID),
           let j = ex.sets.firstIndex(where: { $0.id == ref.setID }) {
            Speech.say("Logged. Set \(j + 1) of \(ex.sets.count)")
        }
    }

    /// Scrolls to where the panel now is.
    private func follow(_ anchor: CGFloat?) {
        guard let id = session?.opened?.ref.setID else { return }
        ui.scroller.calm = calm
        ui.scroller.moved(to: id, anchor: anchor) { scrollRequest = ScrollRequest(id: id) }
    }

    /// A tap on a row: that set becomes the panel, where the row was.
    private func openSet(_ ref: SetRef, reps: Bool = false) {
        guard let session, session.opened?.ref != ref else { return }
        let top = frames.rows[ref.setID]?.minY
        session.open(ref)
        ui.open(ref, reps: reps)
        follow(top)
    }

    private func actions(_ ref: SetRef) -> PanelActions {
        PanelActions(
            press: { session?.press($0) },
            act: { repeating, body in session?.act(repeating: repeating, body) },
            undo: { session?.undo() },
            primary: {
                if session?.isCorrecting == true {
                    let top = ui.scroller.frame.minY
                    ui.reset()
                    session?.backToCurrent()
                    follow(top)
                    ui.settle()
                } else {
                    let had = session?.opened?.ref
                    logging(at: nil) { session?.log() ?? .ignored }
                    if session?.opened?.ref != had { ui.settle() }
                }
            },
            setRPE: { rpe in
                session?.finishTyping()
                store.updateSet(ref.exID, ref.setID) { $0.rpe = rpe }
                if store.set(ref.exID, ref.setID)?.done == true { store.flushSave(wait: false) }
            },
            notDone: store.set(ref.exID, ref.setID)?.done == true ? {
                session?.backToCurrent()
                reopen(ref.exID, ref.setID)
                session?.sync()
            } : nil,
            remove: {
                session?.finishTyping()
                ui.reset()
                removeSet(ref.exID, ref.setID)
                session?.sync()
            })
    }

    private func context(_ ex: ExerciseEntry, _ j: Int) -> PanelContext {
        let last = history.entry(ex.name, store: store).last
        let s = ex.sets[j]
        let back = session?.home.flatMap { home in
            store.exercise(home.exID)?.sets.firstIndex { $0.id == home.setID }.map { $0 + 1 }
        }
        return PanelContext(mode: s.done ? .correcting(number: j + 1, back: back) : .toDo(number: j + 1),
                            number: j + 1, count: ex.sets.count, equipment: store.info(ex.name)?.equipment,
                            lastSet: j > 0 && ex.sets[j - 1].done ? ex.sets[j - 1] : nil,
                            lastTime: j < last.count && last[j].done ? last[j] : nil,
                            rpe: s.rpe, problem: session?.logProblem)
    }

    @ViewBuilder
    private func panelRow(_ ex: ExerciseEntry, _ j: Int, _ opened: InlineSet) -> some View {
        let side: CGFloat = ScreenFit.shared.width <= 375 ? 12 : 16
        InlineSetPanel(set: opened, context: context(ex, j), actions: actions(opened.ref), ui: ui)
            .padding(.vertical, 4)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.rows[opened.ref.setID] = $0 }
            .onDisappear { frames.rows[opened.ref.setID] = nil }
            .listRowInsets(EdgeInsets(top: 0, leading: side, bottom: 0, trailing: side))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// New exercises go at the end. The exercise under way keeps the card; a new one takes it
    /// only when nothing else is left to do (an empty workout, or everything logged).
    private func addExercises(_ names: [String]) {
        guard !names.isEmpty else { return }
        let keep = store.active.flatMap(store.focusExercise)
        withAnimation(.snappy(duration: 0.25)) {
            store.addExercises(names)
            if let keep { store.selectedExerciseID = keep.id }
        }
    }

    /// Finish and Discard: what is typed is applied first, or said why it can't be.
    private func end(_ ending: EndingRequest) {
        if let reason = session?.settleTyping() { refused = reason } else { store.ending = ending }
    }

    private func open(_ page: WorkoutPanel) {
        session?.finishTyping()
        panel = PanelStart(page: page)
    }

    private func finishPanel(_ r: PanelResult) {
        switch r {
        case .editSet(let r): openSet(r)
        case .reopen(let r): reopen(r.exID, r.setID)
        case .deleteSet(let r): removeSet(r.exID, r.setID)
        case .removeExercise(let id): removeExercise(id)
        case .discard: end(.discard)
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
        change {
            store.removeExercise(exID)
            undo = UndoItem(message: "\(ex.name) removed", exercise: ex, index: i, rest: stopped)
        }
    }

    private func removeSet(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let j = ex.sets.firstIndex(where: { $0.id == setID }) else { return }
        let stopped = store.rest.saved(for: setID)
        change {
            store.removeSet(exID, setID)
            undo = UndoItem(message: "Set removed", exercise: ex, index: nil,
                            removedSet: ex.sets[j], setIndex: j, rest: stopped)
        }
    }

    /// Takes the check back: the set keeps its values and becomes the one to do (R06).
    private func reopen(_ exID: UUID, _ setID: UUID) {
        guard let ex = store.exercise(exID), let s = store.set(exID, setID), s.done else { return }
        let stopped = store.rest.saved(for: setID)
        change {
            store.markIncomplete(exID, setID)
            store.pickedSet = SetRef(exID: exID, setID: setID)
            store.selectedExerciseID = exID
            undo = UndoItem(message: "Set marked incomplete", exercise: ex, index: nil, reopened: s, rest: stopped)
        }
        store.flushSave(wait: false)
        session?.sync()
    }

    private func performUndo(_ u: UndoItem) {
        change {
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
        session?.sync()
    }

    // MARK: Header

    /// The clock in the middle, or under the two buttons where large text leaves it no room.
    private func nav(_ w: Workout) -> some View {
        ViewThatFits(in: .horizontal) {
            navButtons { clock(w).padding(.horizontal, 8) }
            VStack(alignment: .leading, spacing: 0) {
                navButtons { EmptyView() }
                clock(w)
            }
        }
        .buttonStyle(RowPressStyle())
        .foregroundStyle(Color.againAccent)
        .frame(minHeight: 48)
    }

    /// The workout's time, or the rest while its row is out of sight: a tap goes there.
    @ViewBuilder
    private func clock(_ w: Workout) -> some View {
        if restAway, restOwner != nil {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                Button { scrollRequest = ScrollRequest(id: AnyHashable(Row.restID), anchor: .center) } label: {
                    Text(store.rest.clockText(at: ctx.date))
                        .font(.display(17, .bold).monospacedDigit())
                        .foregroundStyle(Color.againAccent)
                        .lineLimit(1)
                        .frame(minWidth: 64, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Rest timer, \(store.rest.spokenClock(at: ctx.date))")
                .accessibilityHint("Shows the rest")
                .accessibilityIdentifier("rest-clock")
            }
        } else {
            workoutClock(w)
        }
    }

    private func workoutClock(_ w: Workout) -> some View {
        TimelineView(.periodic(from: w.start, by: 1)) { ctx in
            Text(Fmt.elapsed(ctx.date.timeIntervalSince(w.start)))
                .font(.display(17, .bold).monospacedDigit())
                .foregroundStyle(Color.againInk)
                .lineLimit(1)
                .accessibilityLabel("Workout time, \(Fmt.spoken(ctx.date.timeIntervalSince(w.start)))")
        }
    }

    private func navButtons<Middle: View>(@ViewBuilder _ middle: () -> Middle) -> some View {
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
            middle()
            Spacer(minLength: 0)
            Button { end(.finish) } label: {
                Text("Finish").font(.strong(17)).lineLimit(1).frame(minHeight: 48).contentShape(Rectangle())
            }
            .accessibilityHint("Shows what will be saved")
        }
    }

    private func titleRow(_ w: Workout) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(w.name)
                .font(.display(34, .bold))
                .tracking(-1)
                .foregroundStyle(Color.againInk)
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
            .allowsHitTesting(!ui.settling)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .onChange(of: scrollRequest) { _, r in
                guard let r else { return }
                withAnimation(calm ? nil : .snappy(duration: 0.3)) { proxy.scrollTo(r.id, anchor: r.anchor) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.list = $0 }
        }
    }

    /// One line of the list. Flat, not sets nested in exercises: `scrollTo` finds only the ids of
    /// the outermost ForEach, and it has to find a set.
    private struct Row: Identifiable {
        enum Kind { case header, set(Int, records: Set<UUID>), add, gap(Int), rest }
        static let restID = "rest"
        let id: AnyHashable
        let kind: Kind
        let ex: ExerciseEntry
    }

    private func rows(_ w: Workout) -> [Row] {
        var out: [Row] = []
        let records = history.records(w, store: store)
        for ex in w.exercises {
            let prs = records.intersection(ex.sets.map(\.id))
            out.append(Row(id: ex.id, kind: .header, ex: ex))
            for j in ex.sets.indices {
                // The real rest between two logged sets, unless the running one is still there.
                if j > 0, ex.sets[j - 1].id != restOwner, let s = RealRest.seconds(ex.sets[j - 1], ex.sets[j]) {
                    out.append(Row(id: "gap \(ex.sets[j].id)", kind: .gap(s), ex: ex))
                }
                out.append(Row(id: ex.sets[j].id, kind: .set(j, records: prs), ex: ex))
                if ex.sets[j].id == restOwner { out.append(Row(id: Row.restID, kind: .rest, ex: ex)) }
            }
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
                    .tint(.againDestructive)
            }
        case .set(let j, let records):
            if ex.sets[j].skipped == true, !ex.sets[j].done {
                SkippedSetRow(number: j + 1) {
                    withAnimation(.snappy(duration: 0.25)) { store.setSkipped(exID, ex.sets[j].id, false) }
                }
                .onLongPressGesture { open(.set(SetRef(exID: exID, setID: ex.sets[j].id))) }
                .accessibilityAction(named: "More for set \(j + 1)") { open(.set(SetRef(exID: exID, setID: ex.sets[j].id))) }
                .plainRow()
            } else if let opened = session?.opened, opened.ref.setID == ex.sets[j].id {
                panelRow(ex, j, opened)
            } else {
                setRow(ex, j, records: records, next: next)
            }
        case .gap(let s):
            Text(Fmt.clock(Double(s)))
                .font(.text(13).monospacedDigit())
                .foregroundStyle(Color.againMuted)
                .padding(.leading, 48)
                .accessibilityLabel("Rested \(Fmt.spoken(Double(s)))")
                .plainRow()
        case .rest:
            restRow
        case .add:
            AddSetRow { withAnimation(.snappy(duration: 0.25)) { store.addSet(exID) } }
                .accessibilityLabel("Add a set to \(ex.name)")
                .plainRow()
        }
    }

    private var restRow: some View {
        VStack(spacing: 4) {
            RestRow(rest: store.rest, open: restOpen) { withAnimation(calm ? nil : .snappy(duration: 0.2)) { restOpen.toggle() } }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                    frames.rest = $0
                    checkRest()
                }
                .onDisappear {
                    frames.rest = nil
                    // Scrolled far away, not moved under another set.
                    if restOwner != nil { restAway = true }
                }
            if restOpen {
                RestControls(rest: store.rest, current: store.restChoice) { store.chooseRest($0) }
            }
        }
        .padding(.vertical, 4)
        .plainRow()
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
        let ref = SetRef(exID: exID, setID: s.id)
        let undoLog = session?.lastLogged == ref && session?.canUndoLog == true
        let undoCorrection = session?.sets.correction?.ref == ref && session?.canUndoCorrection == true
        return SetRow(m: SetRowModel(parts: SetPart.parts(v, type, unit),
                                     last: lastSet.map { Lift.text($0, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ") } ?? "—",
                                     done: s.done, current: s.id == next && session?.opened == nil, pr: pr, rpe: s.rpe,
                                     a11y: "\(ex.name), set \(j + 1), \(Lift.text(v, type, unit)), \(s.done ? "done" : "to do")\(pr ? ", record" : "")", undo: undoLog || undoCorrection),
                      onCircle: { tapCircle(ref) },
                      onField: { openSet(ref, reps: $0 == .reps) },
                      onOpen: { openSet(ref) },
                      onUndo: { if undoLog { session?.undoLog() } else { session?.undoCorrection() } })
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
                    .tint(.againDestructive)
            }
    }

    @ViewBuilder
    private func footer(_ w: Workout) -> some View {
        if w.exercises.isEmpty {
            Text("Choose your first exercise to start logging sets.")
                .font(.text(17))
                .foregroundStyle(Color.againMuted)
                .frame(minHeight: 24)
                .padding(.top, 8)
                .plainRow()
        }
        if w.nothingLeft {
            VStack(alignment: .leading, spacing: 4) {
                Text(w.allSetsLogged ? "All \(w.plannedSetCount) sets logged" : "\(w.loggedSetCount) of \(w.plannedSetCount) sets logged")
                    .font(.display(21, .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Color.againInk)
                finishPreview(w)
                BigButton(title: "Finish workout") { end(.finish) }.padding(.top, 12)
            }
            .padding(.top, 20)
            .plainRow()
        }
        BigButton(title: "+ Add exercises", fill: w.exercises.isEmpty ? .accent : .ink) {
            session?.finishTyping()
            showAddExercise = true
        }
            .accessibilityLabel("Add exercises")
            .padding(.top, w.exercises.isEmpty ? 14 : 10)
            .plainRow()
    }

    /// "52 min · 6,240 kg · ↑ 2 records": what Finish will save.
    private func finishPreview(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let volume = w.exercises.reduce(0.0) { $0 + Lift.volume($1.sets, store.logType($1.name)) }
        let recordCount = history.records(w, store: store).count
        return TimelineView(.periodic(from: w.start, by: 30)) { ctx in
            let base = [Fmt.duration(ctx.date.timeIntervalSince(w.start)),
                        volume > 0 ? "\(Fmt.grouped(unit.fromKg(volume))) \(unit.rawValue)" : nil]
                .compactMap { $0 }.joined(separator: " · ")
            Group {
                if recordCount > 0 {
                    Text("\(base) · \(Text("↑").foregroundStyle(Color.againAccent)) \(Text("\(recordCount) \(recordCount == 1 ? "record" : "records")").font(.text(15, .semibold)).foregroundStyle(Color.againInk))")
                } else {
                    Text(base)
                }
            }
            .font(.text(15).monospacedDigit())
            .foregroundStyle(Color.againMuted)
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
            store.rest.start(seconds: store.restLength(ex.id), anchor: ex.sets[1].id)
        }
        // The panel asked for before the screen is up is dropped.
        try? await Task.sleep(for: .seconds(1))
        if args.contains("-demoEditSet") { openSet(SetRef(exID: ex.id, setID: ex.sets[1].id), reps: true) }
        if args.contains("-demoPad") {
            openSet(SetRef(exID: ex.id, setID: ex.sets[2].id))
            session?.act { $0.openTyping(.weight) }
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
