import SwiftUI
import UIKit

/// What the user has typed while editing one set. Nothing reaches the set until Save, and Save writes
/// only the fields whose text changed (docs/data-rules.md, rules 5 and 10).
struct SetDraft: Equatable {
    let type: LogType
    let unit: WeightUnit
    private let initial: [FieldKind: String]
    private(set) var texts: [FieldKind: String]
    /// A set still to do needs every value; an old record without one may stay that way.
    private let isToDo: Bool

    init(_ s: SetEntry, type: LogType, unit: WeightUnit) {
        self.type = type
        self.unit = unit
        isToDo = !s.done
        var t: [FieldKind: String] = [:]
        for k in type.fields {
            t[k] = switch k {
            case .weight: s.weightKg.map { Fmt.number(unit.fromKg($0)) } ?? ""
            case .reps: s.reps.map(String.init) ?? ""
            case .seconds: s.seconds.map { Self.clock(digits: String($0 / 3600 * 10000 + $0 % 3600 / 60 * 100 + $0 % 60)) } ?? ""
            case .distance: s.distanceM.map { Fmt.plain(unit.fromMetres($0), places: 3) } ?? ""
            }
        }
        initial = t
        texts = t
    }

    func text(_ k: FieldKind) -> String { texts[k] ?? "" }

    /// Takes what the keyboard produced and keeps what the field allows.
    mutating func type(_ raw: String, in k: FieldKind) { texts[k] = Self.kept(raw, in: k) }

    private static func kept(_ raw: String, in k: FieldKind) -> String {
        switch k {
        case .reps: return String(raw.filter(\.isASCIIDigit).prefix(3))
        case .seconds: return clock(digits: raw.filter(\.isASCIIDigit))
        case .weight, .distance:
            let places = k == .distance ? 3 : 2
            var out = "", decimals: Int?
            for c in raw.replacingOccurrences(of: ",", with: ".") {
                if c == ".", decimals == nil {
                    decimals = 0
                    out += out.isEmpty ? "0." : "."
                } else if c.isASCIIDigit, (decimals ?? 0) < places, out.count < 5 + places {
                    out.append(c)
                    decimals = decimals.map { $0 + 1 }
                }
            }
            return out
        }
    }

    /// Filled from the right like a microwave: "130" reads 01:30, "10209" reads 1:02:09.
    private static func clock(digits: String) -> String {
        let d = String(digits.drop { $0 == "0" }.prefix(6))
        guard !d.isEmpty else { return "" }
        let p = String(repeating: "0", count: max(0, 4 - d.count)) + d
        let end = "\(p.dropLast(2).suffix(2)):\(p.suffix(2))"
        return p.count > 4 ? "\(p.dropLast(4)):\(end)" : end
    }

    /// Where the caret goes, from the start, in what is kept of the typed text `before` and `after` it.
    /// A time fills from the right, so it stays as far from the end; the others lose their excess at the
    /// end, so it stays behind what is kept of `before`.
    static func caret(before: String, after: String, in k: FieldKind) -> Int {
        let text = kept(before + after, in: k)
        guard k == .seconds else { return min(kept(before, in: k).count, text.count) }
        let at = max(0, text.count - after.count)
        // Never just behind a colon: Delete would only take the colon, which comes straight back.
        return text.prefix(at).last == ":" ? at - 1 : at
    }

    /// The typed time in seconds, or what is wrong with it. 28:75 is not a time.
    private static func time(_ text: String) -> (seconds: Int, problem: String?) {
        let n = Int(text.filter(\.isASCIIDigit)) ?? 0
        let h = n / 10000, m = n / 100 % 100, s = n % 100
        let problem = s > 59 ? "Seconds must be 00–59." : h > 0 && m > 59 ? "Minutes must be 00–59." : n < 1 ? "Enter a time." : nil
        return (h * 3600 + m * 60 + s, problem)
    }

    /// Why the set can't be saved, shown in place of last time. Clearing a value never means zero.
    var problem: (field: FieldKind, message: String)? {
        for k in type.fields {
            let t = text(k)
            let changed = t != initial[k]
            switch k {
            case .weight where t.isEmpty && (changed || (isToDo && type == .weightReps)): return (k, "Enter a weight to save.")
            case .distance where (changed || isToDo) && (Double(t) ?? 0) <= 0: return (k, "Enter a distance.")
            case .reps where (Int(t) ?? 0) < 1: return (k, "Enter at least 1 rep.")
            case .seconds: if let p = Self.time(t).problem { return (k, p) }
            default: continue
            }
        }
        return nil
    }

    func apply(to s: inout SetEntry) {
        for k in type.fields where texts[k] != initial[k] {
            let t = text(k)
            switch k {
            case .weight: s.weightKg = Double(t).map(unit.toKg)
            case .reps: s.reps = Int(t)
            case .seconds: s.seconds = Self.time(t).seconds
            case .distance: s.distanceM = Double(t).map(unit.toMetres)
            }
        }
    }

    static func == (a: SetDraft, b: SetDraft) -> Bool { a.type == b.type && a.unit == b.unit && a.texts == b.texts }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

/// The set being edited, and the field that was tapped.
struct SetEditTarget: Identifiable, Equatable {
    let exID: UUID
    let setID: UUID
    let field: FieldKind
    /// New each time it opens. A set tapped while the sheet is still closing brings the same sheet back;
    /// with `.id` on its content the sheet then starts over instead of keeping the other set's values.
    let id = UUID()

    /// What to open while `open` may be showing: a second tap on the same set leaves its editor alone.
    func unless(open: SetEditTarget?) -> SetEditTarget {
        if let open, open.exID == exID, open.setID == setID { open } else { self }
    }
}

/// "Edit set": the fields over the system keyboard. Cancel or a swipe down leaves the set as it was.
struct EditSetSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    /// "Last time · 135 lb × 5", or nil without history.
    let lastTime: String?
    /// The load drawing opens under the fields while the weight is edited.
    let load: (kind: LoadGraphic.Kind, lastKg: Double?)?
    let firstField: FieldKind
    /// Said in place of last time (editing a finished workout).
    let note: String?
    /// "Remove set…", offered when there is a set to remove. The caller asks before removing.
    let onRemove: (() -> Void)?
    let onSave: (SetDraft) -> Void
    @State private var draft: SetDraft
    @FocusState private var focus: FieldKind?
    private final class Typing {
        weak var field: UITextField?
        /// Something was typed since the field got the focus.
        var edited = false
    }
    @State private var typing = Typing()
    /// Open long enough that a tap outside is meant to close it.
    @State private var settled = false

    init(title: String, draft: SetDraft, lastTime: String?, load: (kind: LoadGraphic.Kind, lastKg: Double?)?,
         firstField: FieldKind, note: String? = nil, onRemove: (() -> Void)? = nil, onSave: @escaping (SetDraft) -> Void) {
        self.title = title
        self.lastTime = lastTime
        self.load = load
        self.firstField = firstField
        self.note = note
        self.onRemove = onRemove
        self.onSave = onSave
        _draft = State(initialValue: draft)
    }

    var body: some View {
        let problem = draft.problem
        VStack(alignment: .leading, spacing: 0) {
            SheetBar(title: "Edit set", cancel: { dismiss() }, done: "Save", enabled: problem == nil) { onSave(draft); dismiss() }
            Text(title)
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(ScreenFit.isLarge ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 19)
                .padding(.top, 4)
                .padding(.bottom, 10)
            fieldsLayout {
                ForEach(draft.type.fields, id: \.self) { field($0, wrong: problem?.field == $0) }
            }
            Text(problem?.message ?? loadNote ?? note ?? lastTime ?? " ")
                .font(.text(17).monospacedDigit())
                .foregroundStyle(problem == nil ? Color.tallyMuted : Color.tallyError)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 52)
                .accessibilityIdentifier("edit-note")
            if showsLoad, let load {
                if load.kind == .barbell {
                    LoadedBar(plates: BarbellLoad.perSide(Double(draft.text(.weight)).map(draft.unit.toKg) ?? 0, draft.unit) ?? [],
                              label: "\(Fmt.number(BarbellLoad.barWeight(draft.unit))) \(draft.unit.rawValue) bar")
                        .padding(.bottom, 12)
                } else {
                    loadRow(load)
                }
            }
            if let onRemove {
                Button { dismiss(); onRemove() } label: {
                    Text("Remove set…").font(.strong(17)).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .foregroundStyle(Color.tallyError)
            }
        }
        .fittedSheet()
        .onAppear { focus = firstField }
        // The second tap of a quick double tap on a value lands beside the opening sheet and would close it.
        .interactiveDismissDisabled(!settled)
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            settled = true
        }
        // The old value is selected, so typing replaces it.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { n in
            guard let f = n.object as? UITextField else { return }
            typing.field = f
            typing.edited = false
            f.selectAll(nil)
            // The field can drop the selection while it settles, and typing would then add to the old value.
            // Never once something is typed: that would select the new digits and lose them.
            for wait in [0, 0.15] {
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                    if f.isFirstResponder, !typing.edited, f.selectedTextRange?.isEmpty ?? true { f.selectAll(nil) }
                }
            }
        }
        // A field being typed in keeps the colour it had when the typing began, so set it by hand.
        .onChange(of: problem?.field) { _, wrong in
            let bad = wrong.map { $0 == focus } ?? false
            typing.field?.textColor = UIColor(bad ? Color.tallyError : Color.tallyInk)
        }
    }

    /// Side by side; under each other with large text, where the width allows only one.
    private var fieldsLayout: AnyLayout {
        ScreenFit.isLarge && !Page.isNarrow ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 10))
    }

    private var editsWeight: Bool { load != nil && (focus ?? firstField) == .weight }

    /// The drawing shows only a load that can really be put on: the plates must add up.
    private var showsLoad: Bool { editsWeight && barbellNote == nil && !draft.text(.weight).isEmpty }

    /// Under the fields while the weight is edited: what to put on the bar, or why there is no drawing.
    private var loadNote: String? {
        guard editsWeight, load?.kind == .barbell, let typed = Double(draft.text(.weight)) else { return nil }
        return barbellNote ?? BarbellLoad.perSide(draft.unit.toKg(typed), draft.unit).map {
            $0.isEmpty ? "Empty bar" : "\(groupedList($0.map(\.weight))) \(draft.unit.rawValue) per side"
        }
    }

    private var barbellNote: String? {
        guard load?.kind == .barbell, let typed = Double(draft.text(.weight)) else { return nil }
        return BarbellLoad.problem(typed, draft.unit)
    }

    private func loadRow(_ load: (kind: LoadGraphic.Kind, lastKg: Double?)) -> some View {
        let kg = Double(draft.text(.weight)).map(draft.unit.toKg) ?? 0
        return HStack(alignment: .center, spacing: 12) {
            Text(CompactLoad.caption(load.kind, value: kg, unit: draft.unit) ?? "")
                .font(.text(15).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
            Spacer(minLength: 0)
            CompactLoad(kind: load.kind, value: kg, last: load.lastKg, unit: draft.unit, scale: 0.6)
        }
        .frame(height: 64)
    }

    private func label(_ k: FieldKind) -> String {
        switch k {
        case .weight:
            switch draft.type {
            case .weightedBodyweight: "Added (\(draft.unit.rawValue))"
            case .assistedBodyweight: "Assist (\(draft.unit.rawValue))"
            default: "Weight (\(draft.unit.rawValue))"
            }
        case .reps: "Reps"
        case .seconds: "Time"
        case .distance: "Distance (\(draft.unit.distanceLabel))"
        }
    }

    /// The field being typed in keeps the raw keys on screen ("2875", a fourth reps digit).
    /// Show what Save would keep instead: "28:75", three digits.
    private func typed(_ raw: String, in k: FieldKind) {
        typing.edited = true
        draft.type(raw, in: k)
        // At once: a write after the next key would lose that key.
        guard let f = typing.field, f.text == raw, raw != draft.text(k) else { return }
        func text(_ from: UITextPosition, _ to: UITextPosition) -> String {
            f.textRange(from: from, to: to).flatMap(f.text(in:)) ?? ""
        }
        let at = f.selectedTextRange?.end ?? f.endOfDocument
        let caret = SetDraft.caret(before: text(f.beginningOfDocument, at), after: text(at, f.endOfDocument), in: k)
        f.text = draft.text(k)
        if let p = f.position(from: f.beginningOfDocument, offset: caret) {
            f.selectedTextRange = f.textRange(from: p, to: p)
        }
    }

    private func field(_ k: FieldKind, wrong: Bool) -> some View {
        let on = focus == k
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let edge = wrong ? Color.tallyError : on ? Color.tallyAccent : Color.tallyFieldBorder
        return VStack(alignment: .leading, spacing: 7) {
            Text(label(k)).font(.text(14)).foregroundStyle(Color.tallyMuted).lineLimit(1).minimumScaleFactor(0.8)
                .frame(minHeight: 19)
            TextField("", text: Binding(get: { draft.text(k) }, set: { typed($0, in: k) }),
                      prompt: Text("—").foregroundStyle(wrong ? Color.tallyError : Color.tallyInk))
                .font(.display(25.5, .semibold).monospacedDigit())
                .foregroundStyle(wrong ? Color.tallyError : Color.tallyInk)
                .tint(edge)
                .keyboardType(k == .weight || k == .distance ? .decimalPad : .numberPad)
                .focused($focus, equals: k)
                .frame(minHeight: 32)
                .accessibilityLabel(label(k))
                .accessibilityIdentifier("edit-\(k)")
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 81, alignment: .leading)
        .overlay { shape.strokeBorder(edge, lineWidth: wrong || on ? 2 : 1) }
        .contentShape(shape)
        .onTapGesture { focus = k }
    }
}

/// The loaded bar seen from the front (W07): the same plates on both ends, the heaviest innermost.
/// Drawn on the design's 320 x 76 canvas.
struct LoadedBar: View {
    let plates: [PlateSpec]
    let label: String

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 320
            func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: min(w, h) / 2 * k)
            }
            ctx.fill(block(8, 34, 304, 8), with: .color(.tallyMuted))
            // One plate stands at 60; more spread around it and get thinner when there are many.
            let pitch = min(20, 92 / CGFloat(max(plates.count, 1)))
            for (i, p) in plates.enumerated() {
                let x = 60 + pitch * (CGFloat(plates.count - 1) / 2 - CGFloat(i))
                let w = min(17, pitch * 0.85), h = max(24, 71 * p.height / 98)
                for center in [x, 320 - x] {
                    ctx.fill(block(center - w / 2, 38 - h / 2, w, h), with: .color(.tallyFill))
                }
            }
        }
        .aspectRatio(320 / 76, contentMode: .fit)
        .overlay(alignment: .top) {
            Text(label).font(.system(size: 17)).foregroundStyle(Color.tallyInk).padding(.top, 8)
        }
        .accessibilityHidden(true)
    }
}
