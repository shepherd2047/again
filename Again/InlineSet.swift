import Foundation

// The set opened inside the workout list: every change applies at once, there is no Save.
// `InlineSet` is one opened set, `InlineSets` what a screen keeps, `LiveSetSession` the live workout.

/// The four values of a set, as stored.
struct StoredValues: Equatable {
    var weightKg: Double?
    var reps: Int?
    var seconds: Int?
    var distanceM: Double?

    init(_ s: SetEntry) { (weightKg, reps, seconds, distanceM) = (s.weightKg, s.reps, s.seconds, s.distanceM) }

    func put(into s: inout SetEntry) { (s.weightKg, s.reps, s.seconds, s.distanceM) = (weightKg, reps, seconds, distanceM) }

    /// One field as it was, when there was a value: not the number its rounded text converts to.
    func put(_ k: FieldKind, into s: inout SetEntry) {
        switch k {
        case .weight: s.weightKg = weightKg ?? s.weightKg
        case .reps: s.reps = reps ?? s.reps
        case .seconds: s.seconds = seconds ?? s.seconds
        case .distance: s.distanceM = distanceM ?? s.distanceM
        }
    }
}

/// How a change left a set. Undo is offered only while it is still like that.
struct SetMark: Equatable {
    var values: StoredValues
    var done: Bool

    init(_ s: SetEntry) { (values, done) = (StoredValues(s), s.done) }
}

/// What the panel of an exercise needs to know.
struct SetSpec: Equatable {
    var type: LogType
    var unit: WeightUnit
    var kind: PanelKind
    /// Where the bar chosen for this exercise is kept.
    var exerciseKey: String
}

extension Store {
    func setSpec(_ name: String) -> SetSpec {
        let type = logType(name)
        return SetSpec(type: type, unit: settings.unit, kind: PanelKind(equipment: info(name)?.equipment, type: type),
                       exerciseKey: exerciseKey(name))
    }

    /// The rest between the sets of this exercise: the one chosen, else where the catalogue starts it,
    /// else the one in Settings.
    func restLength(_ exID: UUID) -> Int {
        guard let name = exercise(exID)?.name else { return settings.restSeconds }
        let key = exerciseKey(name)
        return RestLength.chosen(key, in: restDefaults) ?? Library.byKey[key].flatMap(RestLength.start)
            ?? settings.restSeconds
    }

    /// Nothing left to do in this exercise, and something in another: the rest is the walk there.
    func leavesExercise(_ exID: UUID) -> Bool {
        guard let w = active, let ex = exercise(exID), !ex.sets.contains(where: \.isToDo) else { return false }
        return w.exercises.contains { $0.id != exID && $0.sets.contains(where: \.isToDo) }
    }

    /// The exercise whose set started the rest that runs or ran out.
    var restExercise: ExerciseEntry? {
        guard let id = rest.anchor ?? rest.overAnchor else { return nil }
        return active?.exercises.first { $0.sets.contains { $0.id == id } }
    }

    /// The choice shown as taken under the rest row.
    var restChoice: Int {
        _ = restChoices   // UserDefaults isn't watched; this is what redraws the chips
        guard let ex = restExercise, !leavesExercise(ex.id) else { return Int(rest.initial) }
        return restLength(ex.id)
    }

    /// A length picked under the rest row: for this exercise from now on, and the running rest follows.
    /// Between two exercises it is only that rest.
    func chooseRest(_ seconds: Int) {
        guard let ex = restExercise else { return }
        if !leavesExercise(ex.id) {
            RestLength.store(seconds, exerciseKey(ex.name), in: restDefaults)
            restChoices += 1
        }
        if rest.isActive { rest.setLength(seconds) }
    }

    /// Logs a set as it is shown (`v`), starts the rest and picks what comes next: the next set left
    /// in this exercise, else the next exercise. The circle and the Log button both do this.
    @discardableResult
    func logShown(_ ref: SetRef, as v: SetEntry) -> Bool {
        guard let i0 = exercise(ref.exID)?.sets.firstIndex(where: { $0.id == ref.setID }) else { return false }
        updateSet(ref.exID, ref.setID) { s in
            if s.weightKg == nil { s.weightKg = v.weightKg }
            if s.reps == nil { s.reps = v.reps }
            if s.seconds == nil { s.seconds = v.seconds }
            if s.distanceM == nil { s.distanceM = v.distanceM }
        }
        guard toggleDone(ref.exID, ref.setID) else { return false }
        rest.dismissOver()
        // Off in Settings: none at all.
        if settings.restSeconds > 0 {
            rest.start(seconds: leavesExercise(ref.exID) ? RestLength.betweenExercises : restLength(ref.exID), anchor: ref.setID)
        }
        guard let ex = exercise(ref.exID), let w = active else { return true }
        let after = ex.sets.indices.first { $0 > i0 && ex.sets[$0].isToDo } ?? ex.sets.firstIndex(where: \.isToDo)
        if let j = after {
            pickedSet = SetRef(exID: ref.exID, setID: ex.sets[j].id)
            selectedExerciseID = ref.exID
        } else {
            pickedSet = nil
            if let next = upNext(after: ref.exID, in: w) { selectedExerciseID = next }
        }
        return true
    }
}

/// Where the sets are: the live workout, or the draft of a finished one.
@MainActor protocol SetBook {
    /// As stored; nil when it is gone.
    func stored(_ ref: SetRef) -> SetEntry?
    /// As the list shows it, suggestions filled in.
    func shown(_ ref: SetRef) -> SetEntry?
    mutating func write(_ ref: SetRef, _ change: (inout SetEntry) -> Void)
}

extension WorkoutEdit: SetBook {
    func stored(_ ref: SetRef) -> SetEntry? { set(ref.exID, ref.setID) }
    func shown(_ ref: SetRef) -> SetEntry? { stored(ref) }

    mutating func write(_ ref: SetRef, _ change: (inout SetEntry) -> Void) {
        guard let i = workout.exercises.firstIndex(where: { $0.id == ref.exID }),
              let j = workout.exercises[i].sets.firstIndex(where: { $0.id == ref.setID }) else { return }
        change(&workout.exercises[i].sets[j])
    }
}

/// One opened set. `panel` is what is on screen, with anything half typed; `applied` is what the set
/// has taken. Only a field whose value differs from the applied one is written.
struct InlineSet {
    private struct Step {
        var values: StoredValues
        var applied: SetDraft
        var bar: Double
        var plates: [Double]
    }

    let ref: SetRef
    let spec: SetSpec
    /// Opened on a set already logged.
    let isCorrection: Bool
    private(set) var panel: SetPanelState
    private(set) var applied: SetDraft
    /// The shown values as this panel last knew them: others mean the set changed elsewhere.
    fileprivate(set) var seen: StoredValues
    /// The plates as last applied, for Undo after typing.
    private var plates: [Double]
    private var bar: Double
    private var steps: [Step] = []
    /// The set as stored, and its text, when the panel opened on it.
    private let original: StoredValues
    private let opening: SetDraft
    /// The set as this panel last left it.
    fileprivate(set) var left: SetEntry

    init(_ ref: SetRef, spec: SetSpec, shown: SetEntry, stored: SetEntry? = nil, bar: Double? = nil) {
        self.ref = ref
        self.spec = spec
        isCorrection = shown.done
        let draft = SetDraft(shown, type: spec.type, unit: spec.unit)
        panel = SetPanelState(draft: draft, kind: spec.kind, bar: bar)
        applied = draft
        opening = draft
        original = StoredValues(stored ?? shown)
        left = stored ?? shown
        seen = StoredValues(shown)
        plates = panel.plates
        self.bar = panel.bar
    }

    var canUndo: Bool { !steps.isEmpty }
    /// Typed text the set can't take, and why.
    var invalidTyping: (field: FieldKind, message: String)? {
        for k in panel.fields where panel.text(k) != applied.text(k) {
            if let m = panel.draft.problem(in: k, changed: true) { return (k, m) }
        }
        return nil
    }
    /// Something on screen the set has not taken yet.
    var isTyping: Bool { panel.draft != applied }

    /// A key: stays on screen until the typing ends.
    mutating func press(_ key: SetPanelState.Key) { panel.press(key) }

    /// Anything else the panel does: a step, a plate, a chip, a pick, a page. What it changes is
    /// written at once; leaving the keys, or their field, writes what was typed.
    @discardableResult
    mutating func act<T>(_ s: inout SetEntry, repeating: Bool = false, _ body: (inout SetPanelState) -> T) -> T {
        let before = panel.draft, page = panel.page, field = panel.selected
        let out = body(&panel)
        let leftKeys = page == .type && (panel.page != .type || panel.selected != field)
        commit(&s, panel.fields.filter { leftKeys || panel.draft.text($0) != before.text($0) }, repeating: repeating)
        return out
    }

    /// Done, Log, another set, the app leaving: valid typing is written, anything else goes back.
    mutating func finishTyping(_ s: inout SetEntry) {
        panel.settle()
        commit(&s, panel.fields, repeating: false)
    }

    private mutating func commit(_ s: inout SetEntry, _ fields: [FieldKind], repeating: Bool) {
        let step = Step(values: StoredValues(s), applied: applied, bar: bar, plates: plates)
        var wrote = false
        // Changed elsewhere: the steps back no longer fit.
        if SetMark(s) != SetMark(left) { steps = [] }
        for k in fields where panel.draft.text(k) != applied.text(k) {
            var new = s
            guard panel.draft.problem(in: k, changed: true) == nil else {
                panel.revert(k, to: applied)
                continue
            }
            panel.draft.write(k, to: &new)
            // The value's own spelling: "155." is 155.
            let kept = SetDraft(new, type: spec.type, unit: spec.unit)
            if kept.text(k) != applied.text(k) {
                if kept.text(k) == opening.text(k) { original.put(k, into: &new) }
                s = new
                applied.copy(k, from: kept)
                wrote = true
            }
            panel.revert(k, to: applied)
        }
        if wrote { left = s }
        if !repeating, wrote || panel.bar != bar { steps.append(step) }
        // While digits are on screen the drawing may be ahead of the set.
        if !isTyping { (plates, bar) = (panel.plates, panel.bar) }
    }

    /// One step back, down to the set exactly as it was stored when it was opened.
    @discardableResult
    mutating func undo(_ s: inout SetEntry) -> Bool {
        finishTyping(&s)
        if SetMark(s) != SetMark(left) { steps = [] }
        guard let step = steps.popLast() else { return false }
        step.values.put(into: &s)
        left = s
        applied = step.applied
        panel.restore(step.applied, bar: step.bar, plates: step.plates)
        (plates, bar) = (step.plates, step.bar)
        return true
    }
}

/// What a screen keeps, outside the list's rows: the opened set, and the last correction's Undo.
@MainActor
struct InlineSets {
    private(set) var opened: InlineSet?
    /// A corrected set the panel has moved off, while it can still be undone.
    private(set) var correction: InlineSet?
    var defaults = UserDefaults.standard

    /// Moves the panel to a set; what was typed on the one before is finished first.
    mutating func open(_ ref: SetRef, spec: SetSpec, in book: inout some SetBook) {
        guard opened?.ref != ref else { return }
        close(in: &book)
        guard let shown = book.shown(ref) else { return }
        if let c = correction, c.ref == ref, c.seen == StoredValues(shown), c.spec == spec {
            opened = c
            correction = nil
        } else {
            let bar = spec.kind == .barbell ? BarChoice.weight(spec.exerciseKey, spec.unit, in: defaults) : nil
            opened = InlineSet(ref, spec: spec, shown: shown, stored: book.stored(ref), bar: bar)
        }
    }

    mutating func close(in book: inout some SetBook) {
        finishTyping(in: &book)
        // An RPE given while the panel was on the set is part of what the correction leaves behind.
        if var o = opened, o.isCorrection, o.canUndo, let s = book.stored(o.ref), SetMark(s) == SetMark(o.left) {
            o.left = s
            correction = o
        }
        opened = nil
    }

    /// Drops the panel without writing: its set is gone or changed elsewhere.
    mutating func drop() { opened = nil }

    /// A set was logged: an earlier correction can't be undone any more.
    mutating func forgetCorrection() { correction = nil }

    mutating func press(_ key: SetPanelState.Key) { opened?.press(key) }

    /// Before Finish, Discard or Save: what is typed is applied, unless it can't be, and then this says
    /// why and leaves it on the keys.
    mutating func settleTyping(in book: inout some SetBook) -> String? {
        if let bad = opened?.invalidTyping { return bad.message }
        finishTyping(in: &book)
        return nil
    }

    @discardableResult
    mutating func act<T>(in book: inout some SetBook, repeating: Bool = false, _ body: (inout SetPanelState) -> T) -> T? {
        change(in: &book) { $0.act(&$1, repeating: repeating, body) }
    }

    mutating func finishTyping(in book: inout some SetBook) { change(in: &book) { $0.finishTyping(&$1) } }

    mutating func undo(in book: inout some SetBook) { change(in: &book) { _ = $0.undo(&$1) } }

    /// Undo of the correction the panel has moved off.
    mutating func undoCorrection(in book: inout some SetBook) {
        guard var c = correction, var s = book.stored(c.ref), s == c.left else { return correction = nil }
        let before = s
        c.undo(&s)
        if s != before { book.write(c.ref) { $0 = s } }
        if let shown = book.shown(c.ref) { c.seen = StoredValues(shown) }
        correction = c.canUndo ? c : nil
    }

    private mutating func change<T>(in book: inout some SetBook, _ body: (inout InlineSet, inout SetEntry) -> T) -> T? {
        guard var o = opened, var s = book.stored(o.ref) else { return nil }
        let before = s, bar = o.panel.bar
        let out = body(&o, &s)
        if s != before {
            book.write(o.ref) { $0 = s }
            // Another correction takes the place of the last one.
            if o.isCorrection { correction = nil }
        }
        if o.panel.bar != bar { BarChoice.store(o.panel.bar, o.spec.exerciseKey, o.spec.unit, in: defaults) }
        if let shown = book.shown(o.ref) { o.seen = StoredValues(shown) }
        opened = o
        return out
    }
}

/// The live workout as a `SetBook`.
@MainActor
struct LiveBook: SetBook {
    let store: Store
    let history: LiveHistoryCache

    func stored(_ ref: SetRef) -> SetEntry? { store.set(ref.exID, ref.setID) }

    func shown(_ ref: SetRef) -> SetEntry? {
        guard let ex = store.exercise(ref.exID), let i = ex.sets.firstIndex(where: { $0.id == ref.setID }) else { return nil }
        return LiveHistoryCache.shown(ex, i, last: history.entry(ex.name, store: store).last)
    }

    func write(_ ref: SetRef, _ change: (inout SetEntry) -> Void) { store.updateSet(ref.exID, ref.setID, change) }
}

/// The panel in the live workout. The workout screen owns it (`@State`), so it outlives the rows.
@Observable @MainActor
final class LiveSetSession {
    enum LogResult: Equatable {
        case logged
        /// A value is missing: the keys are now open on it.
        case missing(FieldKind)
        /// What is typed can't be logged: nothing was, and the keys stay.
        case invalid(FieldKind, String)
        /// Too soon after the last tap, or nothing to log here.
        case ignored
    }

    static let tapGuard: TimeInterval = 0.7

    /// What Undo of a logging puts back.
    private struct Logging {
        var ref: SetRef
        var before: SetEntry
        var left: SetEntry
        /// The rest that ran before it.
        var rest: RestTimer.Saved?
        var startedRest: Bool
    }

    private(set) var sets = InlineSets()
    /// While correcting: the set "Back to set N" returns to.
    private(set) var home: SetRef?
    /// The set logged last, for the Undo on its row.
    private(set) var lastLogged: SetRef?
    private var logging: Logging?
    @ObservationIgnored private var tapped: Date?
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let history: LiveHistoryCache
    @ObservationIgnored private let now: () -> Date

    init(store: Store, history: LiveHistoryCache? = nil, defaults: UserDefaults = .standard,
         now: @escaping () -> Date = { .now }) {
        self.store = store
        self.history = history ?? LiveHistoryCache()
        self.now = now
        sets.defaults = defaults
        store.restDefaults = defaults
    }

    private var book: LiveBook { LiveBook(store: store, history: history) }

    var opened: InlineSet? { sets.opened }
    var isCorrecting: Bool { sets.opened?.isCorrection == true }
    var canUndoCorrection: Bool {
        sets.correction.map { c in book.stored(c.ref) == c.left } ?? false
    }
    /// What Log would store now: the set as shown, with what is typed where that is valid. Empty or
    /// invalid typing is not in it, as Log puts it back.
    private var outcome: SetEntry? {
        guard let o = opened, !o.isCorrection, var s = book.shown(o.ref) else { return nil }
        for k in o.panel.fields where o.panel.text(k) != o.applied.text(k) && o.panel.draft.problem(in: k, changed: true) == nil {
            o.panel.draft.write(k, to: &s)
        }
        return s
    }

    /// "Log 155 lb × 5": exactly what a tap would store, also while something else is on the keys.
    var logLabel: String {
        guard let o = opened, o.invalidTyping == nil, let s = outcome else { return "Log" }
        let values = SetPanelState(draft: SetDraft(s, type: o.spec.type, unit: o.spec.unit), kind: o.spec.kind).valueText
        return ["Log", values].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The value Log still needs.
    var missing: FieldKind? {
        guard let o = opened, let s = outcome else { return nil }
        return Lift.missingField(s, o.spec.type)
    }

    /// Why Log is off: "Enter at least 1 rep.".
    var logProblem: String? {
        if let o = opened, !o.isCorrection, let bad = o.invalidTyping { return bad.message }
        guard let o = opened, let s = outcome, let k = missing else { return nil }
        return SetDraft(s, type: o.spec.type, unit: o.spec.unit).problem(in: k, changed: false)
    }

    /// The logged row can offer Undo: until the next log, while the set is as that log left it.
    var canUndoLog: Bool {
        guard let l = logging, let s = store.set(l.ref.exID, l.ref.setID) else { return false }
        return s == l.left
    }

    /// The set as it was before the log, open again. The rest this log started stops and the one it
    /// replaced comes back; a rest skipped or started since is left alone.
    func undoLog() {
        finishTyping()
        guard canUndoLog, let l = logging else {
            logging = nil
            lastLogged = nil
            return
        }
        if opened?.ref == l.ref { sets.drop() }
        if sets.correction?.ref == l.ref { sets.forgetCorrection() }
        store.updateSet(l.ref.exID, l.ref.setID) { $0 = l.before }
        if l.startedRest {
            let running = store.rest.anchor == l.ref.setID
            store.rest.stopIfAnchored(l.ref.setID)
            if running { store.rest.restore(l.rest) }
        }
        logging = nil
        lastLogged = nil
        open(l.ref)
        store.flushSave(wait: false)
    }

    /// Keeps the panel on the current set; call when the workout changes under it.
    func sync() {
        var b = book
        if let o = sets.opened {
            if let s = b.stored(o.ref), let shown = b.shown(o.ref), s.done == o.isCorrection, o.seen == StoredValues(shown),
               o.spec.unit == store.settings.unit,
               o.isCorrection || o.ref == store.active.flatMap(store.nextSet) { return }
            // Still there and still the same set: finish its typing. Else it is stale.
            if b.stored(o.ref).map({ $0.done == o.isCorrection }) == true, o.isTyping { sets.close(in: &b) } else { sets.drop() }
        }
        goHome()
    }

    /// Back on the current set: the one a correction left, else the workout's next one. None: no panel.
    private func goHome() {
        let back = home.flatMap { store.set($0.exID, $0.setID)?.isToDo == true ? $0 : nil }
        home = nil
        if let back { select(back) }
        if let next = back ?? store.active.flatMap(store.nextSet) { move(to: next) }
    }

    private func select(_ ref: SetRef) {
        store.selectedExerciseID = ref.exID
        if store.set(ref.exID, ref.setID)?.done == false { store.pickedSet = ref }
    }

    /// A tap on a row: that set becomes the panel. A skipped one does not open.
    func open(_ ref: SetRef) {
        guard let s = store.set(ref.exID, ref.setID), s.done || s.skipped != true, opened?.ref != ref else { return }
        if s.done {
            if !isCorrecting { home = store.active.flatMap(store.nextSet) }
        } else {
            home = nil
        }
        finishTyping()
        select(ref)
        move(to: ref)
    }

    private func move(to ref: SetRef) {
        guard let ex = store.exercise(ref.exID) else { return }
        var b = book
        sets.open(ref, spec: store.setSpec(ex.name), in: &b)
    }

    /// "Back to set N": the next tap on that button's place must not log.
    func backToCurrent() {
        guard isCorrecting else { return }
        tapped = now()
        var b = book
        sets.close(in: &b)
        goHome()
    }

    func press(_ key: SetPanelState.Key) { sets.press(key) }

    @discardableResult
    func act<T>(repeating: Bool = false, _ body: (inout SetPanelState) -> T) -> T? {
        var b = book
        let logged = isCorrecting ? opened.flatMap { b.stored($0.ref) } : nil
        let out = sets.act(in: &b, repeating: repeating, body)
        saveIfCorrected(logged)
        return out
    }

    /// Done and closing the keys.
    func finishTyping() {
        var b = book
        let logged = isCorrecting ? opened.flatMap { b.stored($0.ref) } : nil
        sets.finishTyping(in: &b)
        saveIfCorrected(logged)
    }

    /// The app leaving: what is applied goes to disk. Typed text stays on the keys, in memory only.
    func background() { store.flushSave(wait: true) }

    /// Call before Finish and Discard: nil when nothing stands in the way, else why the typed text
    /// can't be applied.
    func settleTyping() -> String? {
        var b = book
        let logged = isCorrecting ? opened.flatMap { b.stored($0.ref) } : nil
        let problem = sets.settleTyping(in: &b)
        saveIfCorrected(logged)
        return problem
    }

    func undo() {
        var b = book
        let logged = isCorrecting ? opened.flatMap { b.stored($0.ref) } : nil
        sets.undo(in: &b)
        saveIfCorrected(logged)
    }

    func undoCorrection() {
        var b = book
        sets.undoCorrection(in: &b)
        store.flushSave(wait: false)
    }

    private func saveIfCorrected(_ before: SetEntry?) {
        if let before, let ref = opened?.ref, book.stored(ref) != before { store.flushSave(wait: false) }
    }

    /// The Log button. The next set opens.
    @discardableResult
    func log() -> LogResult {
        guard let o = opened, !o.isCorrection else { return .ignored }
        if let t = tapped, now().timeIntervalSince(t) < Self.tapGuard { return .ignored }
        return logRow(o.ref)
    }

    /// The circle on a row still to do; never a logged set.
    @discardableResult
    func logRow(_ ref: SetRef) -> LogResult {
        guard store.set(ref.exID, ref.setID)?.done == false else { return .ignored }
        if let o = opened, o.ref == ref, let bad = o.invalidTyping { return .invalid(bad.field, bad.message) }
        finishTyping()
        guard let v = book.shown(ref) else { return .ignored }
        if let missing = Lift.missingField(v, store.logType(ex: ref.exID)) {
            open(ref)
            act { $0.openTyping(missing) }
            return .missing(missing)
        }
        var b = book
        // Before the set is logged, so that it doesn't count as a correction.
        sets.close(in: &b)
        guard let before = store.set(ref.exID, ref.setID) else { return .ignored }
        let rest = store.rest.saved, resting = store.settings.restSeconds > 0
        guard store.logShown(ref, as: v) else { return .ignored }
        logging = Logging(ref: ref, before: before, left: store.set(ref.exID, ref.setID) ?? before, rest: rest,
                          startedRest: resting)
        tapped = now()
        lastLogged = ref
        home = nil
        sets.forgetCorrection()
        store.flushSave(wait: false)
        sync()
        return .logged
    }
}
