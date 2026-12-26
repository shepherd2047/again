import Foundation

// What the "Edit set" panel does, apart from how it looks: plates and bars, key entry, steps and undo.
// Every value goes into a `SetDraft` as text, and only its Save writes to the set.

// MARK: Plates

struct PlateSpec: Equatable {
    let weight: Double
    /// Diameter next to the biggest plate, and thickness in points, as drawn.
    let diameter: Double
    let thickness: Double
}

enum BarbellLoad {
    static func barWeight(_ unit: WeightUnit) -> Double { unit == .kg ? 20 : 45 }
    static func bars(_ unit: WeightUnit) -> [Double] { unit == .kg ? [20, 15, 10, 7.5] : [45, 35, 25, 15] }

    static let kgPlates: [PlateSpec] = [
        PlateSpec(weight: 25, diameter: 1, thickness: 24),
        PlateSpec(weight: 20, diameter: 1, thickness: 23),
        PlateSpec(weight: 15, diameter: 0.89, thickness: 22),
        PlateSpec(weight: 10, diameter: 0.73, thickness: 20),
        PlateSpec(weight: 5, diameter: 0.52, thickness: 19),
        PlateSpec(weight: 2.5, diameter: 0.43, thickness: 18),
        PlateSpec(weight: 1.25, diameter: 0.36, thickness: 17),
        PlateSpec(weight: 0.5, diameter: 0.30, thickness: 16),
    ]

    static let lbPlates: [PlateSpec] = [
        PlateSpec(weight: 45, diameter: 1, thickness: 24),
        PlateSpec(weight: 35, diameter: 0.82, thickness: 22),
        PlateSpec(weight: 25, diameter: 0.68, thickness: 21),
        PlateSpec(weight: 10, diameter: 0.53, thickness: 19),
        PlateSpec(weight: 5, diameter: 0.45, thickness: 18),
        PlateSpec(weight: 2.5, diameter: 0.37, thickness: 17),
        PlateSpec(weight: 1.25, diameter: 0.31, thickness: 16),
    ]

    static func plates(_ unit: WeightUnit) -> [PlateSpec] { unit == .kg ? kgPlates : lbPlates }

    /// The heaviest total plates are worked out for: twice what anyone lifts. More is a mistyped weight.
    static func most(_ unit: WeightUnit) -> Double { unit == .kg ? 1000 : 2000 }

    /// Plates for one side that make this total exactly, heaviest first; for a total no plates make, the
    /// nearest one below. Nil when the weight is below the bar or above `most`.
    static func perSide(_ totalKg: Double, _ unit: WeightUnit, bar: Double? = nil) -> [PlateSpec]? {
        let total = unit.fromKg(totalKg), side = (total - (bar ?? barWeight(unit))) / 2
        guard side > -0.001, total < most(unit) + 0.001 else { return nil }
        let plates = plates(unit)
        // Counted in steps every plate is a whole number of.
        let step = unit == .kg ? 0.25 : 1.25
        let sizes = plates.map { Int(($0.weight / step).rounded()) }
        var left = Int((max(0, side) / step + 0.002).rounded(.down))
        // The way a bar is usually loaded: the heaviest plate that fits, each time (45 + 10 + 5, not 35 + 25).
        var usual: [PlateSpec] = [], rest = left
        for (i, size) in sizes.enumerated() {
            while rest >= size { usual.append(plates[i]); rest -= size }
        }
        if rest == 0 { return usual }
        // That misses it (3 x 0.5 kg): the fewest plates that make it.
        // fewest[n]: plates needed for n steps, nil when no combination makes it.
        var fewest: [Int?] = [0]
        for n in stride(from: 1, through: left, by: 1) {
            fewest.append(sizes.compactMap { $0 <= n ? fewest[n - $0] : nil }.min().map { $0 + 1 })
        }
        while fewest[left] == nil { left -= 1 }
        var out: [PlateSpec] = []
        while left > 0, let need = fewest[left],
              let i = sizes.indices.first(where: { sizes[$0] <= left && fewest[left - sizes[$0]] == need - 1 }) {
            out.append(plates[i])
            left -= sizes[i]
        }
        return out
    }

    /// Why no plates are drawn for this total (in `unit`), or nil when they add up to it exactly.
    static func problem(_ total: Double, _ unit: WeightUnit, bar: Double? = nil) -> String? {
        let bar = bar ?? barWeight(unit)
        guard total < most(unit) + 0.001 else {
            return "Over \(Fmt.grouped(most(unit))) \(unit.rawValue). Check the weight."
        }
        guard let plates = perSide(unit.toKg(total), unit, bar: bar) else {
            return "Below the \(Fmt.number(bar)) \(unit.rawValue) bar."
        }
        let made = bar + 2 * plates.reduce(0) { $0 + $1.weight }
        return abs(made - total) > 0.001 ? "No exact plate match." : nil
    }

    /// The nearest totals below and above that plates do make. Below the bar, only the bar itself.
    static func nearest(_ total: Double, _ unit: WeightUnit, bar: Double) -> [Double] {
        if total < bar { return [bar] }
        guard total < most(unit) else { return [] }
        let step = unit == .kg ? 0.5 : 2.5
        let at = (total - bar) / step
        func first(from k: Double, by d: Double) -> Double? {
            var k = k
            while k >= 0, bar + k * step <= most(unit) {
                let t = bar + k * step
                if problem(t, unit, bar: bar) == nil { return t }
                k += d
            }
            return nil
        }
        return [first(from: at.rounded(.down), by: -1), first(from: at.rounded(.up), by: 1)].compactMap { $0 }
    }

    /// Plates hung on a belt for this added weight (in `unit`): as many as it takes, heaviest first,
    /// the nearest below when they can't make it.
    static func belt(_ added: Double, _ unit: WeightUnit) -> [PlateSpec] {
        var left = min(added, most(unit)), out: [PlateSpec] = []
        for p in plates(unit) {
            while left >= p.weight - 0.001 { out.append(p); left -= p.weight }
        }
        return out
    }
}

/// "25 + 10 + 2.5", with repeats grouped: "2 × 25 + 5".
func groupedList(_ weights: [Double]) -> String {
    var parts: [String] = []
    var i = 0
    while i < weights.count {
        var n = 1
        while i + n < weights.count, weights[i + n] == weights[i] { n += 1 }
        let w = Fmt.number(weights[i])
        parts.append(n > 1 ? "\(n) × \(w)" : w)
        i += n
    }
    return parts.joined(separator: " + ")
}

/// The bar chosen for each exercise. Kept in UserDefaults, never in the workout file.
enum BarChoice {
    static func key(_ exercise: String, _ unit: WeightUnit) -> String { "barWeight.\(exercise).\(unit.rawValue)" }

    static func weight(_ exercise: String, _ unit: WeightUnit, in defaults: UserDefaults = .standard) -> Double {
        let stored = defaults.double(forKey: key(exercise, unit))
        return BarbellLoad.bars(unit).contains(stored) ? stored : BarbellLoad.barWeight(unit)
    }

    static func store(_ bar: Double, _ exercise: String, _ unit: WeightUnit, in defaults: UserDefaults = .standard) {
        defaults.set(bar, forKey: key(exercise, unit))
    }
}

// MARK: Kinds

/// Which panel an exercise gets.
enum PanelKind: CaseIterable {
    case barbell, number, dumbbell, kettlebell, machine, cable, weighted, assisted, reps, duration, distance

    init(equipment: Equipment?, type: LogType) {
        switch type {
        case .weightedBodyweight: self = .weighted
        case .assistedBodyweight: self = .assisted
        case .reps: self = .reps
        case .duration: self = .duration
        case .distanceDuration: self = .distance
        case .weightReps:
            switch equipment {
            case .barbell?: self = .barbell
            case .dumbbell?: self = .dumbbell
            case .kettlebell?: self = .kettlebell
            case .machine?: self = .machine
            case .cable?: self = .cable
            default: self = .number
            }
        }
    }

    /// Loaded with plates.
    var hasPlates: Bool { self == .barbell || self == .weighted }
    var hasWeight: Bool { self != .reps && self != .duration && self != .distance }

    /// Between two weight cells, and one press of − or +.
    func step(_ unit: WeightUnit) -> Double {
        switch self {
        case .dumbbell: unit == .kg ? 2.5 : 5
        case .kettlebell: unit == .kg ? 4 : 5
        default: unit.step
        }
    }
}

// MARK: Panel

struct SetPanelState {
    enum Key: Equatable { case digit(Int), point, delete }

    /// The page on screen: the set, the plates (or common values), or the keypad.
    enum Page: Equatable { case main, pick, type }

    /// Why the plates are not the weight shown, and what would put it right. Save stays on.
    struct PlateProblem: Equatable {
        var message: String
        var near: [Double] = []
        var changeBar = false
        var hasButtons: Bool { !near.isEmpty || changeBar }
    }

    /// Left of More on the main page.
    enum BottomRow: Equatable {
        case fix(PlateProblem)
        case note
        /// Everything the earlier set has is what is shown.
        case same(String)
        /// Fills every value from it.
        case use(String, SetEntry)
        case empty
    }

    /// Under the number on the plates page.
    enum Hint: Equatable {
        case fix(PlateProblem)
        case text(String)
    }

    private struct Snapshot {
        var draft: SetDraft
        var plates: [Double]
        var bar: Double
    }

    let kind: PanelKind
    private(set) var draft: SetDraft
    private(set) var selected: FieldKind
    private(set) var page = Page.main
    /// Typing what goes on each side of the bar instead of the total.
    private(set) var eachSide = false
    /// Its own text, with the weight field's rules.
    private(set) var sideText = ""
    private(set) var bar: Double
    /// The plates on one side of the barbell, heaviest first.
    private(set) var plates: [Double] = []
    /// False while digits are being typed: what is wrong with the plates waits for the typing to stop.
    private(set) var settled = true
    private let opened: SetDraft
    /// The next key replaces the value.
    private var fresh = true
    /// Keys typed in a row are one step to undo.
    private var inRun = false
    private var history: [Snapshot] = []
    static let undoLimit = 50

    init(draft: SetDraft, kind: PanelKind, bar: Double? = nil) {
        self.draft = draft
        self.opened = draft
        self.kind = kind
        self.bar = bar ?? BarbellLoad.barWeight(draft.unit)
        selected = draft.type.fields[0]
        load()
    }

    var unit: WeightUnit { draft.unit }
    var fields: [FieldKind] { draft.type.fields }
    var canUndo: Bool { !history.isEmpty }
    /// The next key replaces what is shown.
    var replacing: Bool { fresh }
    /// "Empty bar", or "No weight" on the belt, would change something.
    var canEmpty: Bool {
        switch kind {
        case .barbell: !(loaded && plates.isEmpty)
        case .weighted: text(.weight) != "0"
        default: false
        }
    }
    /// The value the picture is drawn from.
    var pictureField: FieldKind { kind.hasWeight ? .weight : fields[0] }
    func text(_ k: FieldKind) -> String { draft.text(k) }
    var weight: Double? { kind.hasWeight ? Double(draft.text(.weight)) : nil }
    private var sum: Double { plates.reduce(0, +) }

    /// The plates make the weight shown.
    var loaded: Bool {
        guard let w = weight else { return false }
        return abs(bar + 2 * sum - w) < 0.001
    }

    /// The plates to draw: on one side of the bar, or on the belt.
    var drawn: [Double] {
        kind == .weighted ? BarbellLoad.belt(weight ?? 0, unit).map(\.weight) : plates
    }

    /// The drawing is not the weight shown.
    var unloadable: Bool {
        guard let w = weight else { return false }
        switch kind {
        case .barbell: return !loaded
        case .weighted: return abs(drawn.reduce(0, +) - w) > 0.001
        default: return false
        }
    }

    private mutating func load() {
        guard kind == .barbell else { return }
        plates = weight.flatMap { BarbellLoad.perSide(unit.toKg($0), unit, bar: bar) }?.map(\.weight) ?? []
    }

    /// The typing has stopped.
    mutating func settle() {
        guard !settled else { return }
        settled = true
        load()
    }

    /// Anything but a key ends the run of typing.
    private mutating func interrupt() {
        settle()
        inRun = false
        fresh = true
    }

    private var snapshot: Snapshot { Snapshot(draft: draft, plates: plates, bar: bar) }

    private mutating func remember(_ s: Snapshot) {
        history.append(s)
        if history.count > Self.undoLimit { history.removeFirst() }
    }

    /// One step to undo, only when something did change. A repeat of a held button adds none.
    private mutating func change(repeating: Bool = false, _ body: (inout SetPanelState) -> Void) {
        let before = snapshot
        body(&self)
        if !repeating, before.draft != draft || before.plates != plates || before.bar != bar { remember(before) }
    }

    private mutating func write(_ value: Double) { draft.type(Fmt.number(value), in: .weight) }

    // MARK: Actions

    private mutating func open(_ new: Page, _ k: FieldKind) {
        interrupt()
        page = new
        eachSide = false
        selected = k
    }

    /// The plates, or the common values. Distance and time open on distance.
    mutating func openPick() { open(.pick, kind.hasWeight ? .weight : fields[0]) }

    /// The keypad, on the total.
    mutating func openTyping(_ k: FieldKind) {
        guard fields.contains(k) else { return }
        open(.type, k)
    }

    /// Done and Back: the values stay.
    mutating func done() { open(.main, fields[0]) }

    /// "Distance | Time" on the common values.
    mutating func select(_ k: FieldKind) {
        guard fields.contains(k) else { return }
        interrupt()
        selected = k
    }

    /// What is on each side now; nothing without a weight or below the bar.
    private var currentSide: String {
        guard let w = weight, w >= bar else { return "" }
        return Fmt.number((w - bar) / 2)
    }

    mutating func setEachSide(_ on: Bool) {
        guard kind == .barbell, page == .type, selected == .weight, on != eachSide else { return }
        interrupt()
        eachSide = on
        sideText = on ? currentSide : ""
    }

    /// A key on "each side": after each one the total is bar + 2 × side.
    private mutating func pressSide(_ key: Key) {
        var raw = fresh ? "" : sideText
        switch key {
        case .delete: raw = String(raw.dropLast())
        case .digit(let d): raw += String(d)
        case .point:
            if raw.contains(".") { return }
            raw += "."
        }
        var kept = draft
        kept.type(raw, in: .weight)
        let side = kept.text(.weight)
        let total = Double(side).map { Fmt.number(bar + 2 * $0) } ?? ""
        var new = draft
        new.type(total, in: .weight)
        // A total too long for the field would be cut to another number.
        guard Double(new.text(.weight)) == Double(total) else { return }
        let before = snapshot
        sideText = side
        draft = new
        fresh = false
        if draft != before.draft, !inRun {
            remember(before)
            inRun = true
        }
        settled = false
        if weight == nil {
            plates = []
        } else if let w = weight, BarbellLoad.problem(w, unit, bar: bar) == nil {
            load()
        }
    }

    mutating func press(_ key: Key) {
        if eachSide { return pressSide(key) }
        let k = selected, now = draft.text(k)
        let base = fresh ? "" : now
        let raw: String
        if k == .seconds {
            let old = String(base.filter(\.isNumber).drop { $0 == "0" })
            switch key {
            case .delete: raw = String(old.dropLast())
            case .digit(let d): raw = old + String(d)
            case .point: raw = old + "00"
            }
            if raw.drop(while: { $0 == "0" }).count > 6 { return }
        } else {
            switch key {
            case .delete: raw = String(base.dropLast())
            case .digit(let d): raw = base + String(d)
            case .point:
                if k == .reps || base.contains(".") { return }
                raw = base + "."
            }
        }
        let before = snapshot
        draft.type(raw, in: k)
        fresh = false
        if draft.text(k) != now, !inRun {
            remember(before)
            inRun = true
        }
        if k == .weight {
            settled = false
            // Plates that make it show at once; anything else waits until the typing stops.
            if kind == .barbell, let w = weight, BarbellLoad.problem(w, unit, bar: bar) == nil { load() }
        }
    }

    /// A tap on a plate in the rack: a pair on the bar, one on the belt. Returns what to say.
    @discardableResult
    mutating func add(_ plate: Double) -> String {
        interrupt()
        selected = .weight
        let off = kind == .barbell && weight != nil && !loaded
        change { s in
            if s.kind == .weighted {
                s.write((s.weight ?? 0) + plate)
            } else {
                s.plates = (s.plates + [plate]).sorted(by: >)
                s.write(s.bar + 2 * s.sum)
            }
        }
        if kind == .weighted { return "+\(Fmt.number(plate)) on the belt" }
        return "\(off ? "From plates: " : "")+\(Fmt.number(plate)) each side · \(text(.weight))"
    }

    /// Takes off one of the drawn plates, the outermost without `index`.
    @discardableResult
    mutating func takeOff(at index: Int? = nil) -> String? {
        // Just typed, and the bar still shows the plates of an earlier weight: the tap only brings
        // the drawing up to date, so that no other plate comes off than the one seen.
        let stale = kind == .barbell && !settled && !loaded
        interrupt()
        guard !stale else { return nil }
        let on = drawn
        let i = index ?? on.count - 1
        guard on.indices.contains(i) else { return nil }
        let plate = on[i]
        selected = .weight
        change { s in
            if s.kind == .weighted {
                s.write(max(0, (s.weight ?? 0) - plate))
            } else {
                s.plates.remove(at: i)
                s.write(s.bar + 2 * s.sum)
            }
        }
        return "−\(Fmt.number(plate))" + (kind == .weighted ? "" : " each side")
    }

    /// "Empty bar", or "No weight" on the belt.
    mutating func empty() {
        interrupt()
        selected = .weight
        change { s in
            if s.kind == .weighted {
                s.write(0)
            } else {
                s.plates = []
                s.write(s.bar)
            }
        }
    }

    /// Keeps the plates, so the total changes. A weight the plates don't make stays as it is.
    mutating func setBar(_ new: Double) {
        interrupt()
        guard new != bar else { return }
        change { s in
            let keepPlates = s.loaded
            s.bar = new
            if keepPlates { s.write(new + 2 * s.sum) } else { s.load() }
        }
    }

    /// A cell, a strip value or a "near" button.
    mutating func pick(_ value: String, in k: FieldKind, repeating: Bool = false) {
        interrupt()
        selected = k
        change(repeating: repeating) { s in
            let old = s.draft.text(k)
            s.draft.type(value, in: k)
            if k == .weight, s.draft.text(k) != old { s.load() }
        }
    }

    /// An earlier set: every value it has. One it lacks stays.
    mutating func fill(from set: SetEntry) {
        interrupt()
        let source = SetDraft(set, type: draft.type, unit: unit)
        change { s in
            let old = s.draft.text(.weight)
            for k in s.fields where !source.text(k).isEmpty { s.draft.type(source.text(k), in: k) }
            if s.draft.text(.weight) != old { s.load() }
        }
    }

    /// The barbell's − stops at the bar; nothing else is ever held back.
    func canDecrease(_ k: FieldKind) -> Bool {
        guard kind == .barbell, k == .weight, let w = weight else { return true }
        return w > bar
    }

    /// − or +. `repeating`: a held button past its first step, which is the one Undo takes back.
    mutating func step(_ k: FieldKind, by delta: Double, repeating: Bool = false) {
        let now = draft.text(k)
        let value: String
        if kind == .barbell, k == .weight {
            // From empty either button gives the bar. − never goes below it, and never raises a value.
            guard canDecrease(k) || delta > 0 else { return settle() }
            value = Fmt.number(Double(now).map { delta < 0 ? max(bar, $0 + delta) : $0 + delta } ?? bar)
        } else {
            // Less than nothing is still nothing: an empty field stays empty, not 0.
            if delta < 0, now.isEmpty { return settle() }
            switch k {
            case .weight: value = Fmt.number(max(0, (Double(now) ?? 0) + delta))
            case .distance: value = Fmt.plain(max(0, (Double(now) ?? 0) + delta), places: 3)
            case .reps: value = String(min(999, max(1, (Int(now) ?? 0) + Int(delta))))
            case .seconds: value = Self.digits(max(1, Self.seconds(now) + Int(delta)))
            }
        }
        pick(value, in: k, repeating: repeating)
    }

    /// One press of − or + on the main page.
    func mainStep(_ k: FieldKind) -> Double {
        switch k {
        case .weight: kind.step(unit)
        case .reps: 1
        case .seconds: 15
        case .distance: 0.1
        }
    }

    @discardableResult
    mutating func undo() -> Bool {
        interrupt()
        guard let s = history.popLast() else { return false }
        draft = s.draft
        plates = s.plates
        bar = s.bar
        return true
    }

    // MARK: Put back

    /// One field back to what `source` has. The plates are worked out again only for another number.
    mutating func revert(_ k: FieldKind, to source: SetDraft) {
        let old = draft.text(k)
        draft.copy(k, from: source)
        settled = true
        fresh = true
        if k == .weight, Double(old) != Double(draft.text(k)) || !loaded { load() }
    }

    /// The values, bar and plates as they were.
    mutating func restore(_ old: SetDraft, bar: Double, plates: [Double]) {
        interrupt()
        draft = old
        self.bar = bar
        self.plates = plates
    }

    // MARK: What to show

    /// The seconds in "01:30" or "1:02:09".
    static func seconds(_ text: String) -> Int {
        text.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }

    /// The keys that type this many seconds: 90 is "130".
    static func digits(_ seconds: Int) -> String {
        String(seconds / 3600 * 10000 + seconds % 3600 / 60 * 100 + seconds % 60)
    }

    static let quickReps = ["5", "8", "10", "12", "15", "20", "25", "30"]
    static let quickTimes = [30, 45, 60, 90, 120, 180, 300, 600]

    /// The common values of a kind without plates.
    var cells: [String] {
        switch fields.count > 1 && kind.hasWeight ? .weight : selected {
        case .weight:
            let step = kind.step(unit)
            let first = Double(opened.text(.weight)).map { max(step, ($0 / step).rounded() * step - 3 * step) } ?? step
            return (0..<8).map { Fmt.number(first + Double($0) * step) }
        case .reps: return Self.quickReps
        case .seconds: return Self.quickTimes.map { Self.clock($0) }
        case .distance: return ["1", "2", "3", "5", "8", "10", "15", unit == .kg ? "21.1" : "13.1"]
        }
    }

    /// The field the cells set.
    var cellField: FieldKind { kind.hasWeight ? .weight : selected }

    private static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    func isCurrent(_ value: String, in k: FieldKind) -> Bool {
        if k == .seconds { return draft.text(k) == value }
        return Double(value) != nil && Double(value) == Double(draft.text(k))
    }

    /// Reps beside a weight are chips on the keypad.
    var stripReps: [String]? {
        guard kind.hasWeight else { return nil }
        let most = max(Int(opened.text(.reps)) ?? 0, Int(draft.text(.reps)) ?? 0)
        return (most > 12 ? [6, 8, 10, 12, 15, 20] : [3, 5, 6, 8, 10, 12]).map(String.init)
    }

    /// The − and + beside the keypad of a value that has them.
    var typingSteps: [(label: String, delta: Double)] {
        switch selected {
        case .seconds: [("−1 min", -60), ("+1 min", 60)]
        case .distance: [("−1", -1), ("+1", 1)]
        case .reps: kind.hasWeight ? [] : [("−5", -5), ("+5", 5)]
        case .weight: []
        }
    }

    // MARK: Problems and the rows that answer them

    /// The drawing is not the weight shown; said once the typing has stopped.
    var plateProblem: PlateProblem? {
        guard settled, unloadable, let w = weight else { return nil }
        if kind == .weighted { return PlateProblem(message: "added, not loadable") }
        if w > BarbellLoad.most(unit) {
            return PlateProblem(message: BarbellLoad.problem(w, unit, bar: bar) ?? "")
        }
        let near = BarbellLoad.nearest(w, unit, bar: bar)
        if w < bar {
            return PlateProblem(message: "Lighter than the \(Fmt.number(bar)) \(unit.rawValue) bar", near: near, changeBar: true)
        }
        return PlateProblem(message: "Plates can’t make \(text(.weight))", near: near)
    }

    /// The set done just above, else the same set last time.
    static func earlier(_ lastSet: SetEntry?, _ lastTime: SetEntry?) -> (name: String, set: SetEntry)? {
        lastSet.map { ("last set", $0) } ?? lastTime.map { ("last time", $0) }
    }

    /// Every value the earlier set has is the text shown.
    func matches(_ set: SetEntry) -> Bool {
        let source = SetDraft(set, type: draft.type, unit: unit)
        return fields.allSatisfy { source.text($0).isEmpty || source.text($0) == draft.text($0) }
    }

    func bottomRow(finished: Bool, lastSet: SetEntry?, lastTime: SetEntry?) -> BottomRow {
        if let p = plateProblem, p.hasButtons { return .fix(p) }
        if finished { return .note }
        guard let e = Self.earlier(lastSet, lastTime) else { return .empty }
        return matches(e.set) ? .same(e.name) : .use(e.name, e.set)
    }

    var hint: Hint {
        if let p = plateProblem, p.hasButtons { return .fix(p) }
        let belt = kind == .weighted, on = drawn
        if on.count > 1 { return .text(groupedList(on) + (belt ? " on the belt" : " per side")) }
        return .text(belt ? "Tap a plate to hang it on the belt" : "Tap a plate to add one to each side")
    }

    /// The line under a number.
    func caption(_ k: FieldKind) -> String {
        switch k {
        case .reps: return "reps"
        case .seconds: return "time"
        case .distance: return "distance"
        case .weight: break
        }
        switch kind {
        case .barbell:
            guard let w = weight else { return "no weight yet" }
            // Half typed, and below the bar so far.
            guard w >= bar else { return " " }
            let other = bar == BarbellLoad.barWeight(unit) ? nil : "\(Fmt.number(bar)) \(unit.rawValue) bar"
            if w - bar < 0.001 { return other.map { "empty \($0)" } ?? "empty bar" }
            return "\(Fmt.number((w - bar) / 2)) per side" + (other.map { " · \($0)" } ?? "")
        case .weighted: return "added weight"
        case .assisted: return "assist"
        case .dumbbell: return "each dumbbell"
        case .kettlebell: return "kettlebell"
        default: return "weight"
        }
    }

    /// What the button under the picture says.
    var pickTitle: String {
        switch kind {
        case .barbell, .weighted: "Plates"
        case .reps: "Pick reps"
        case .duration: "Common times"
        case .distance: "Common values"
        default: "Pick a weight"
        }
    }

    func unitName(_ k: FieldKind) -> String {
        switch k {
        case .weight: unit.rawValue
        case .distance: unit.distanceLabel
        default: ""
        }
    }

    /// "135 × 8", "5 · 28:10": an earlier set in words.
    static func chipText(_ set: SetEntry, type: LogType, unit: WeightUnit) -> String {
        let d = SetDraft(set, type: type, unit: unit)
        return type.fields.map { d.text($0) }.filter { !$0.isEmpty }
            .joined(separator: type == .distanceDuration ? " · " : " × ")
    }

    var saveLabel: String {
        guard draft.problem == nil else { return "Save" }
        return ["Save", valueText].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "155 lb × 5": the values as the Save and Log buttons say them.
    var valueText: String {
        var parts: [String] = []
        for k in fields where !text(k).isEmpty {
            switch k {
            case .weight, .distance: parts.append("\(text(k)) \(unitName(k))")
            case .reps: parts.append(fields.count == 1 || parts.isEmpty ? "\(text(k)) reps" : text(k))
            case .seconds: parts.append(text(k))
            }
        }
        return parts.joined(separator: draft.type == .distanceDuration ? " · " : " × ")
    }
}

/// Shown numbers use the locale's decimal separator; the draft keeps ".".
func localNumbers(_ text: String, _ locale: Locale = .current) -> String {
    let separator = locale.decimalSeparator ?? "."
    guard separator != "." else { return text }
    // Only a point between digits: a sentence keeps its full stop.
    return text.replacingOccurrences(of: #"(?<=\d)\.(?=\d|$| )"#, with: separator, options: .regularExpression)
}

// MARK: Sizes

/// Where everything sits, by the room inside the safe areas of the sheet (design b-final-spec.md).
/// The bottom is stacked up from Save; the header stays at the top; the picture takes what is left.
struct PanelMetrics: Equatable {
    var margin, headerTop, headerGap, pictureGap, pill: CGFloat
    /// The main page from the bottom: Save, gap, last set and More, gap, reps, gap, weight, gap, the pill.
    var save, saveGap, row, rowGap, reps, repsGap, weight, weightGap: CGFloat
    var stepWidth, circle, digits, repsDigits, stepFont: CGFloat
    /// The other pages: how far each zone's top is above Save's bottom.
    var boxUp, hintUp, gridUp, switchUp, keysUp: CGFloat
    var box, boxDigits, sideDigits, cell, cellGap, switchHeight, key: CGFloat

    static let header: CGFloat = 48, picture: ClosedRange<CGFloat> = 96...260

    static let tall = PanelMetrics(
        margin: 16, headerTop: 15, headerGap: 20, pictureGap: 8, pill: 40,
        save: 66, saveGap: 16, row: 56, rowGap: 22, reps: 100, repsGap: 20, weight: 136, weightGap: 52,
        stepWidth: 84, circle: 92, digits: 76, repsDigits: 56, stepFont: 28,
        boxUp: 508, hintUp: 402, gridUp: 348, switchUp: 388, keysUp: 324,
        box: 100, boxDigits: 62, sideDigits: 54, cell: 92, cellGap: 8, switchHeight: 54, key: 61)
    static let mid = PanelMetrics(
        margin: 16, headerTop: 15, headerGap: 20, pictureGap: 8, pill: 40,
        save: 62, saveGap: 14, row: 52, rowGap: 18, reps: 92, repsGap: 18, weight: 124, weightGap: 41,
        stepWidth: 78, circle: 84, digits: 70, repsDigits: 50, stepFont: 28,
        boxUp: 461, hintUp: 359, gridUp: 305, switchUp: 353, keysUp: 295,
        box: 96, boxDigits: 62, sideDigits: 54, cell: 80, cellGap: 8, switchHeight: 52, key: 55)
    static let compact = PanelMetrics(
        margin: 12, headerTop: 4, headerGap: 10, pictureGap: 10, pill: 36,
        save: 56, saveGap: 8, row: 48, rowGap: 10, reps: 76, repsGap: 10, weight: 100, weightGap: 61,
        stepWidth: 70, circle: 72, digits: 56, repsDigits: 40, stepFont: 24,
        boxUp: 409, hintUp: 315, gridUp: 261, switchUp: 315, keysUp: 258,
        box: 88, boxDigits: 50, sideDigits: 44, cell: 68, cellGap: 6, switchHeight: 52, key: 47)

    static func fitting(height: CGFloat) -> PanelMetrics { height >= 800 ? .tall : height >= 720 ? .mid : .compact }

    struct Frames: Equatable {
        var header, picture, pill, weight, reps, row, save, box, hint, grid, switcher, keys: CGRect
    }

    /// `indicator`: with a home indicator Save sits 10 pt into the bottom safe area, else 10 above the edge.
    func frames(width: CGFloat, height: CGFloat, indicator: Bool) -> Frames {
        var m = self
        let bottom = height + (indicator ? 10 : -10), headerEnd = headerTop + Self.header
        func pillTop(_ m: PanelMetrics) -> CGFloat {
            bottom - m.save - m.saveGap - m.row - m.rowGap - m.reps - m.repsGap - m.weight - m.weightGap - m.pill
        }
        // Short of room: the picture shrinks, then the gaps, then the rows.
        var short = Self.picture.lowerBound - (pillTop(m) - pictureGap - headerEnd - headerGap)
        for (part, least) in [(\PanelMetrics.weightGap, 8.0), (\.repsGap, 8), (\.rowGap, 8), (\.saveGap, 8), (\.weight, 100), (\.reps, 72)] {
            let off = min(max(0, short), max(0, m[keyPath: part] - CGFloat(least)))
            m[keyPath: part] -= off
            short -= off
        }
        let x = margin, w = width - 2 * margin
        func at(_ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: max(0, h)) }
        let save = at(bottom - m.save, m.save)
        let row = at(save.minY - m.saveGap - m.row, m.row)
        let reps = at(row.minY - m.rowGap - m.reps, m.reps)
        let weight = at(reps.minY - m.repsGap - m.weight, m.weight)
        let pill = at(weight.minY - m.weightGap - m.pill, m.pill)
        let top = headerEnd + headerGap, room = pill.minY - pictureGap - top
        let high = min(room, Self.picture.upperBound)
        let box = at(bottom - boxUp, self.box)
        return Frames(
            header: at(headerTop, Self.header),
            picture: at(top + max(0, room - high) / 2, high),
            pill: pill, weight: weight, reps: reps, row: row, save: save,
            box: box,
            hint: at(bottom - hintUp, 48),
            grid: at(bottom - gridUp, 2 * cell + cellGap),
            switcher: at(bottom - switchUp, switchHeight),
            keys: at(bottom - keysUp, 4 * key))
    }
}
