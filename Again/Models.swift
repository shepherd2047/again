import Foundation

struct SetEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var weightKg: Double?
    var reps: Int?
    /// Time for duration and distance exercises.
    var seconds: Int?
    /// Metres, for distance exercises.
    var distanceM: Double?
    var rpe: Double?
    var done: Bool = false
    /// When the set was logged in the live workout (shown while editing it). Nil for older data.
    var loggedAt: Date?
    /// Passed over in the live workout: stays in the plan, counts as neither logged nor to do.
    /// Nil or false otherwise, and always on a logged set. (Save file version 2.)
    var skipped: Bool?

    /// Still waiting to be done.
    var isToDo: Bool { !done && skipped != true }
}

struct ExerciseEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var note: String = ""
    var sets: [SetEntry] = []
}

struct Workout: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var start: Date
    var end: Date?
    var exercises: [ExerciseEntry] = []
    /// Set on sample workouts added from Settings, so they can be cleared without touching real ones.
    var sample: Bool? = nil

    static func defaultName(for date: Date = .now) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 4..<12: return "Morning workout"
        case 12..<17: return "Afternoon workout"
        default: return "Evening workout"
        }
    }

    var doneSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }
}

// MARK: Tolerant decoding (docs/data-rules.md, rule 2)
//
// Swift's synthesised Decodable ignores property defaults: every non-optional key is required,
// so one missing key anywhere fails the whole save file. These decoders give every field that
// has a sensible default that default when its key is missing. Keys that identify or carry user
// data (a workout's start, an exercise's name) stay required: a file without them is not ours.

extension KeyedDecodingContainer {
    /// The value, or nil when the key is missing, null, or holds something this build can't read.
    func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}

extension SetEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg)
        reps = try c.decodeIfPresent(Int.self, forKey: .reps)
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds)
        distanceM = try c.decodeIfPresent(Double.self, forKey: .distanceM)
        rpe = try c.decodeIfPresent(Double.self, forKey: .rpe)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        loggedAt = try c.decodeIfPresent(Date.self, forKey: .loggedAt)
        skipped = try c.decodeIfPresent(Bool.self, forKey: .skipped)
    }
}

extension ExerciseEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        sets = try c.decodeIfPresent([SetEntry].self, forKey: .sets) ?? []
    }
}

extension Workout {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        exercises = try c.decodeIfPresent([ExerciseEntry].self, forKey: .exercises) ?? []
        sample = try c.decodeIfPresent(Bool.self, forKey: .sample)
    }
}

extension TemplateItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        exerciseName = try c.decode(String.self, forKey: .exerciseName)
        sets = try c.decodeIfPresent(Int.self, forKey: .sets) ?? 3
    }
}

extension Template {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        // With neither, it is something else: read as a blank template, its data would be lost.
        guard c.contains(.name) || c.contains(.items) else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "no template"))
        }
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        items = try c.decodeIfPresent([TemplateItem].self, forKey: .items) ?? []
    }
}

enum WeightUnit: String, Codable, CaseIterable {
    case kg, lb

    static let lbPerKg = 2.20462262185

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg * Self.lbPerKg }
    func toKg(_ value: Double) -> Double { self == .kg ? value : value / Self.lbPerKg }
    /// Stepper increment, in this unit.
    var step: Double { self == .kg ? 2.5 : 5 }

    /// Distances follow the weight unit: km with kg, miles with lb.
    var distanceLabel: String { self == .kg ? "km" : "mi" }
    func fromMetres(_ m: Double) -> Double { self == .kg ? m / 1000 : m / 1609.344 }
    func toMetres(_ v: Double) -> Double { self == .kg ? v * 1000 : v * 1609.344 }
}

enum LastTimeMode: String, Codable, CaseIterable {
    case any, sameName
}

enum Appearance: String, Codable, CaseIterable {
    case system, light, dark
}

struct Settings: Codable, Equatable {
    var unit: WeightUnit = .kg { didSet { chosen(.unit) } }
    var restSeconds: Int = 90 { didSet { chosen(.restSeconds) } }
    /// Which earlier session feeds the live screen's placeholders and "Last time" caption.
    var lastTime: LastTimeMode = .any { didSet { chosen(.lastTime) } }
    var appearance: Appearance = .system { didSet { chosen(.appearance) } }
    /// Optional first name, set in Settings.
    var name: String = "" { didSet { chosen(.name) } }
    /// Workouts per week that Progress and the summary measure against.
    var weeklyGoal: Int = 3 { didSet { chosen(.weeklyGoal) } }

    enum CodingKeys: String, CodingKey { case unit, restSeconds, lastTime, appearance, name, weeklyGoal }
    /// What the file holds for a setting that can't be read, whose default is used meanwhile. Written back
    /// until that setting is chosen, be it the same value.
    private var damaged: [CodingKeys: JSONValue] = [:]
    /// The same for something that isn't settings at all, until any of them is chosen.
    private var damagedWhole: JSONValue?
    var isWhole: Bool { damaged.isEmpty && damagedWhole == nil }

    private mutating func chosen(_ key: CodingKeys) {
        damaged[key] = nil
        damagedWhole = nil
    }

    init() {}

    // Tolerates files written before a field existed, and values this build does not know
    // (a setting is never worth losing the history over).
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            damagedWhole = try JSONValue(from: decoder)
            return
        }
        var bad: [CodingKeys: JSONValue] = [:]
        func read<T: Decodable>(_ key: CodingKeys, _ usual: T) throws -> T {
            if let v = c.lenient(T.self, key) { return v }
            bad[key] = try c.decodeIfPresent(JSONValue.self, forKey: key)
            return usual
        }
        unit = try read(.unit, .kg)
        restSeconds = try read(.restSeconds, 90)
        lastTime = try read(.lastTime, .any)
        appearance = try read(.appearance, .system)
        name = try read(.name, "")
        weeklyGoal = try read(.weeklyGoal, 3)
        damaged = bad
    }

    func encode(to encoder: Encoder) throws {
        if let damagedWhole { return try damagedWhole.encode(to: encoder) }
        var c = encoder.container(keyedBy: CodingKeys.self)
        func write<T: Encodable>(_ key: CodingKeys, _ v: T) throws {
            if let raw = damaged[key] { try c.encode(raw, forKey: key) } else { try c.encode(v, forKey: key) }
        }
        try write(.unit, unit)
        try write(.restSeconds, restSeconds)
        try write(.lastTime, lastTime)
        try write(.appearance, appearance)
        try write(.name, name)
        try write(.weeklyGoal, weeklyGoal)
    }
}

struct TemplateItem: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var exerciseName: String
    var sets: Int = 3
}

struct Template: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var items: [TemplateItem] = []

    /// "3 × Squat, 3 × Romanian deadlift"
    var summary: String {
        items.isEmpty ? "No exercises yet" : items.map { "\($0.sets) × \($0.exerciseName)" }.joined(separator: ", ")
    }
}

enum BodyPart: String, Codable, CaseIterable, Identifiable {
    case chest = "Chest", back = "Back", shoulders = "Shoulders", arms = "Arms", legs = "Legs", core = "Core"
    case fullBody = "Full body", cardio = "Cardio", other = "Other"
    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        self = BodyPart(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

enum Equipment: String, Codable, CaseIterable, Identifiable {
    case barbell = "Barbell", dumbbell = "Dumbbell", machine = "Machine", cable = "Cable", bodyweight = "Bodyweight"
    case kettlebell = "Kettlebell", smithMachine = "Smith machine", ezBar = "EZ bar", trapBar = "Trap bar"
    case band = "Band", other = "Other"
    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        self = Equipment(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

/// What a set of this exercise records.
enum LogType: String, Codable, CaseIterable {
    case weightReps, reps, duration, distanceDuration, weightedBodyweight, assistedBodyweight

    init(from decoder: Decoder) throws {
        self = LogType(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .weightReps
    }

    /// The values entered for each set, in order.
    var fields: [FieldKind] {
        switch self {
        case .weightReps, .weightedBodyweight, .assistedBodyweight: [.weight, .reps]
        case .reps: [.reps]
        case .duration: [.seconds]
        case .distanceDuration: [.distance, .seconds]
        }
    }

    var usesWeight: Bool { fields.contains(.weight) }

}

struct ExerciseInfo: Codable, Identifiable, Equatable, Hashable {
    var name: String
    var bodyPart: BodyPart?
    var equipment: Equipment?
    var logType: LogType?
    var aliases: [String]?
    var primaryMuscles: [String]?
    var secondaryMuscles: [String]?
    var cues: [String]?
    /// Removed by the owner while still used somewhere: kept for its log type, offered nowhere. Nil
    /// otherwise. (Save file version 3.)
    var hidden: Bool?
    /// The entry as it stands in the file when a detail of it can't be read; written back instead of the
    /// rest. So a change must be made in it too: only `rename` and `setHidden` do.
    private(set) var raw: JSONValue?
    var id: String { name.lowercased() }

    private enum CodingKeys: String, CodingKey {
        case name, bodyPart, equipment, logType, aliases, primaryMuscles, secondaryMuscles, cues, hidden
    }

    var type: LogType { logType ?? .weightReps }

    init(name: String, bodyPart: BodyPart? = nil, equipment: Equipment? = nil, logType: LogType? = nil) {
        self.name = name; self.bodyPart = bodyPart; self.equipment = equipment; self.logType = logType
    }

    /// Name and log type decide how sets are shown and must be right; a bad detail is only left out.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        logType = try c.decodeIfPresent(LogType.self, forKey: .logType)
        var bad = false
        func detail<T: Decodable>(_ key: CodingKeys) -> T? {
            do { return try c.decodeIfPresent(T.self, forKey: key) } catch { bad = true; return nil }
        }
        bodyPart = detail(.bodyPart)
        equipment = detail(.equipment)
        aliases = detail(.aliases)
        primaryMuscles = detail(.primaryMuscles)
        secondaryMuscles = detail(.secondaryMuscles)
        cues = detail(.cues)
        hidden = detail(.hidden)
        if bad { raw = try JSONValue(from: decoder) }
    }

    func encode(to encoder: Encoder) throws {
        if let raw { return try raw.encode(to: encoder) }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(bodyPart, forKey: .bodyPart)
        try c.encodeIfPresent(equipment, forKey: .equipment)
        try c.encodeIfPresent(logType, forKey: .logType)
        try c.encodeIfPresent(aliases, forKey: .aliases)
        try c.encodeIfPresent(primaryMuscles, forKey: .primaryMuscles)
        try c.encodeIfPresent(secondaryMuscles, forKey: .secondaryMuscles)
        try c.encodeIfPresent(cues, forKey: .cues)
        try c.encodeIfPresent(hidden, forKey: .hidden)
    }

    var isHidden: Bool { hidden == true }

    /// The new name, also inside `raw`, whose other keys stay exactly as they are.
    mutating func rename(to new: String) {
        name = new
        setRaw(.name, .string(new))
    }

    mutating func setHidden(_ on: Bool) {
        hidden = on ? true : nil
        setRaw(.hidden, on ? .bool(true) : nil)
    }

    private mutating func setRaw(_ key: CodingKeys, _ value: JSONValue?) {
        guard case .object(var o)? = raw else { return }
        o[key.rawValue] = value
        raw = .object(o)
    }

    func matches(_ query: String) -> Bool {
        name.localizedCaseInsensitiveContains(query)
            || (aliases ?? []).contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

enum Lift {
    /// Estimated one-rep max: weight × (1 + reps/30); just the weight for a single.
    static func e1RM(_ s: SetEntry) -> Double {
        guard let w = s.weightKg, w > 0, let r = s.reps, r > 0 else { return 0 }
        return r == 1 ? w : w * (1 + Double(r) / 30)
    }

    /// True when the set has its last field: reps for loaded, assisted and reps-only work, time for
    /// timed and distance work. The live screen won't log a set without it, and the edit sheet
    /// drops one whose last field is cleared (docs/data-rules.md, rule 10).
    static func isLoggable(_ s: SetEntry, _ type: LogType) -> Bool {
        switch type.fields.last {
        case .reps?: (s.reps ?? 0) > 0
        case .seconds?: (s.seconds ?? 0) > 0
        default: true
        }
    }

    /// The first value a set needs before it can be logged from the live screen, or nil.
    /// Never filled in as zero: the editor opens on it instead.
    static func missingField(_ s: SetEntry, _ type: LogType) -> FieldKind? {
        type.fields.first { k in
            switch k {
            case .weight: type == .weightReps && s.weightKg == nil
            case .reps: (s.reps ?? 0) < 1
            case .seconds: (s.seconds ?? 0) < 1
            case .distance: (s.distanceM ?? 0) <= 0
            }
        }
    }

    static func volume(_ sets: [SetEntry]) -> Double {
        sets.reduce(0) { t, s in
            guard s.done, let w = s.weightKg, let r = s.reps else { return t }
            return t + w * Double(r)
        }
    }

    /// Volume that counts: none for assisted, reps-only, timed or distance work.
    static func volume(_ sets: [SetEntry], _ type: LogType) -> Double {
        switch type {
        case .weightReps, .weightedBodyweight: volume(sets)
        default: 0
        }
    }

    /// Higher is better. Used for records: estimated max for loaded lifts, most reps,
    /// longest time, furthest distance, and least assistance (given at least one rep).
    static func score(_ s: SetEntry, _ type: LogType) -> Double? {
        switch type {
        case .weightReps, .weightedBodyweight:
            let v = e1RM(s); return v > 0 ? v : nil
        case .reps: return s.reps.flatMap { $0 > 0 ? Double($0) : nil }
        case .duration: return s.seconds.flatMap { $0 > 0 ? Double($0) : nil }
        case .distanceDuration: return s.distanceM.flatMap { $0 > 0 ? $0 : nil }
        case .assistedBodyweight:
            // No weight written down is unknown, not "no assistance": it can't be the best.
            guard let r = s.reps, r > 0, let w = s.weightKg else { return nil }
            return -w + Double(r) / 1000
        }
    }

    /// "95 kg × 8", "12 reps", "01:30", "5.2 km · 28:10", "+20 kg × 6", "30 kg assist × 8"
    static func text(_ s: SetEntry, _ type: LogType, _ unit: WeightUnit, compact: Bool = false) -> String {
        let reps = s.reps.map(String.init) ?? "—"
        let sep = compact ? "×" : " × "
        func wt(_ prefix: String) -> String {
            let n = s.weightKg.map { Fmt.amount(unit.fromKg($0)) } ?? "—"
            return compact ? "\(prefix)\(n)" : "\(prefix)\(n) \(unit.rawValue)"
        }
        switch type {
        case .weightReps:
            guard (s.weightKg ?? 0) > 0 else { return compact ? reps : "\(reps) reps" }
            return wt("") + sep + reps
        case .weightedBodyweight:
            guard (s.weightKg ?? 0) > 0 else { return compact ? reps : "\(reps) reps" }
            return wt("+") + sep + reps
        case .assistedBodyweight:
            guard (s.weightKg ?? 0) > 0 else { return compact ? reps : "\(reps) reps" }
            return wt("") + " assist" + sep + reps
        case .reps: return compact ? reps : "\(reps) reps"
        case .duration: return s.seconds.map(Fmt.time) ?? "—"
        case .distanceDuration:
            let d = s.distanceM.map { Fmt.amount(unit.fromMetres($0), places: 3) + (compact ? "" : " \(unit.distanceLabel)") } ?? "—"
            let t = s.seconds.map(Fmt.time) ?? "—"
            return "\(d) · \(t)"
        }
    }
}

enum FieldKind: Equatable { case weight, reps, seconds, distance }

enum Fmt {
    /// 100 -> "100", 62.5 -> "62.5", 61.234 -> "61.23"
    static func number(_ d: Double) -> String {
        let r = (d * 100).rounded() / 100
        if r == r.rounded(), abs(r) < 1e9 { return String(Int(r)) }
        var s = String(format: "%.2f", r)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    /// A set's value: at most `places` decimals, no trailing zeros, and never a real amount shown as 0.
    static func amount(_ d: Double, places: Int = 2) -> String {
        let s = plain(d, places: places)
        return d > 0 && s == "0" ? "<" + String(format: "%.\(places)f", pow(10, -Double(places))) : s
    }

    /// The same as a number to type over.
    static func plain(_ d: Double, places: Int) -> String {
        let unit = pow(10, Double(places))
        let r = (d * unit).rounded() / unit
        guard r != r.rounded() || abs(r) >= 1e9 else { return String(Int(r)) }
        var s = String(format: "%.\(places)f", r)
        while s.hasSuffix("0") { s.removeLast() }
        return s.hasSuffix(".") ? String(s.dropLast()) : s
    }

    /// A logged time: 01:30, and from an hour on 1:02:09
    static func time(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }

    /// Countdown style: 1:30
    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    /// Elapsed style: 14:05 or 1:02:09
    static func elapsed(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// 5610 -> "5,610"
    static func grouped(_ d: Double) -> String {
        Int(d.rounded()).formatted(.number.grouping(.automatic))
    }

    /// "4 Dec"
    static func dayMonth(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated))
    }

    /// For VoiceOver: "1 hour, 5 minutes". Whole minutes, so a running clock doesn't change every second.
    static func spoken(_ t: TimeInterval) -> String {
        Duration.seconds(max(0, Int(t / 60)) * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }

    /// Summary style: 52 min, 1 h 05 min
    static func duration(_ t: TimeInterval) -> String {
        let m = max(0, Int(t / 60))
        return m >= 60 ? String(format: "%d h %02d min", m / 60, m % 60) : "\(m) min"
    }
}
