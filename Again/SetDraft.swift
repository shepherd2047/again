import Foundation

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

    /// Takes what the keys produced and keeps what the field allows.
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
            if let m = problem(in: k, changed: text(k) != initial[k]) { return (k, m) }
        }
        return nil
    }

    /// What is wrong with one field's text; `changed`: the user put it there.
    func problem(in k: FieldKind, changed: Bool) -> String? {
        let t = text(k)
        switch k {
        case .weight: return t.isEmpty && (changed || (isToDo && type == .weightReps)) ? "Enter a weight to save." : nil
        case .distance: return (changed || isToDo) && (Double(t) ?? 0) <= 0 ? "Enter a distance." : nil
        case .reps: return (Int(t) ?? 0) < 1 ? "Enter at least 1 rep." : nil
        case .seconds: return Self.time(t).problem
        }
    }

    func apply(to s: inout SetEntry) {
        for k in type.fields where texts[k] != initial[k] { write(k, to: &s) }
    }

    /// Writes one field's text into the set, changed or not.
    func write(_ k: FieldKind, to s: inout SetEntry) {
        let t = text(k)
        switch k {
        case .weight: s.weightKg = Double(t).map(unit.toKg)
        case .reps: s.reps = Int(t)
        case .seconds: s.seconds = Self.time(t).seconds
        case .distance: s.distanceM = Double(t).map(unit.toMetres)
        }
    }

    /// Takes one field's text exactly as another draft has it.
    mutating func copy(_ k: FieldKind, from other: SetDraft) { texts[k] = other.texts[k] }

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
