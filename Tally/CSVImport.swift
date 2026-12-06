import Foundation

// Imports workout history exported as CSV from another workout logger: one row per
// set, with columns such as Date, Workout Name, Duration, Exercise Name, Set Order,
// Weight, Reps, Distance, Seconds, Notes, Workout Notes and RPE. Columns are found by
// header name, so their order does not matter and missing optional ones are fine.
//
// Pure Foundation, no UI: `CSVImport.plan` turns the file into workouts and custom
// exercises without touching the store; `Store.applyImport` (ImportSheet.swift) saves them.

/// What an import would add, shown for review before anything is saved.
struct ImportPlan {
    /// New workouts, oldest first. Each is marked `imported`.
    var workouts: [Workout] = []
    /// Exercises that are not in the library and not yet custom; added as the owner's own.
    var newCustom: [ExerciseInfo] = []
    /// Name in the file -> library exercise it was matched to.
    var matched: [String: String] = [:]
    /// Names in the file kept as the owner's own exercises (new or already custom).
    var custom: [String] = []
    /// Workouts in the file that are already in the app (start within a minute), not imported again.
    var duplicates = 0
    var setCount = 0
    /// Rest-timer rows and rows with no values.
    var skippedRows = 0
    /// Workout-level notes are not shown in the app yet; counted so the sheet can say so.
    var workoutNotes = 0

    var first: Date? { workouts.first?.start }
    var last: Date? { workouts.last?.start }
}

enum CSVImportError: LocalizedError {
    case unreadable
    case missingColumns([String])
    case noWorkouts

    var errorDescription: String? {
        switch self {
        case .unreadable: "The file could not be read as text."
        case .missingColumns(let c): "This doesn’t look like a workout export. Missing columns: \(c.joined(separator: ", "))."
        case .noWorkouts: "No workouts were found in the file."
        }
    }
}

enum CSVImport {
    struct Options {
        /// Unit of the Weight column (the file doesn't say).
        var weightUnit: WeightUnit = .lb
        /// Unit of the Distance column: true for miles, false for kilometres.
        var distanceInMiles = true
    }

    /// - Parameters:
    ///   - lookup: finds a built-in exercise by lower-cased name or alias.
    ///   - customNames: lower-cased names of exercises the owner already made.
    ///   - existingStarts: start times of workouts already in the app (for duplicates).
    static func plan(_ text: String, options: Options,
                     lookup: @escaping (String) -> ExerciseInfo?,
                     customNames: Set<String>,
                     existingStarts: Set<Date>) throws -> ImportPlan {
        let table = CSV.parse(text)
        guard let header = table.first else { throw CSVImportError.noWorkouts }
        let cols = Columns(header)
        let missing = [("Date", cols.date), ("Exercise Name", cols.exercise), ("Reps", cols.reps), ("Weight", cols.weight)]
            .filter { $0.1 == nil }.map(\.0)
        guard missing.isEmpty else { throw CSVImportError.missingColumns(missing) }

        var plan = ImportPlan()
        let matcher = ExerciseMatcher(lookup: lookup)

        // 1. Group rows into workouts (by date + name) and exercises (consecutive rows).
        struct RawSet { var weight: Double; var reps: Double; var seconds: Double; var distance: Double; var rpe: Double?
            var weightUnit: WeightUnit?; var distanceUnit: String? }
        struct RawExercise { var name: String; var note = ""; var sets: [RawSet] = [] }
        struct RawWorkout { var key: String; var date: Date; var name: String; var duration: TimeInterval?
            var note = ""; var exercises: [RawExercise] = [] }

        var workouts: [RawWorkout] = []
        var index: [String: Int] = [:]
        for row in table.dropFirst() {
            func v(_ i: Int?) -> String {
                guard let i, i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let dateText = v(cols.date)
            let exName = v(cols.exercise)
            guard let date = parseDate(dateText), !exName.isEmpty else { plan.skippedRows += 1; continue }
            let wName = v(cols.workoutName)
            let key = dateText + "\u{1F}" + wName
            let wi: Int
            if let i = index[key] {
                wi = i
            } else {
                wi = workouts.count
                index[key] = wi
                workouts.append(RawWorkout(key: key, date: date, name: wName, duration: parseDuration(v(cols.duration))))
            }
            let wNote = v(cols.workoutNotes)
            if workouts[wi].note.isEmpty, !wNote.isEmpty { workouts[wi].note = wNote }

            if v(cols.setOrder).caseInsensitiveCompare("Rest Timer") == .orderedSame { plan.skippedRows += 1; continue }

            if workouts[wi].exercises.last?.name != exName {
                workouts[wi].exercises.append(RawExercise(name: exName))
            }
            let ei = workouts[wi].exercises.count - 1
            let note = cleanNote(v(cols.notes))
            if workouts[wi].exercises[ei].note.isEmpty, !note.isEmpty { workouts[wi].exercises[ei].note = note }

            let set = RawSet(weight: number(v(cols.weight)), reps: number(v(cols.reps)),
                             seconds: number(v(cols.seconds)), distance: number(v(cols.distance)),
                             rpe: Double(v(cols.rpe)).flatMap { $0 > 0 ? $0 : nil },
                             weightUnit: WeightUnit(rawValue: v(cols.weightUnit).lowercased().replacingOccurrences(of: "lbs", with: "lb")),
                             distanceUnit: v(cols.distanceUnit).lowercased())
            if set.weight <= 0, set.reps <= 0, set.seconds <= 0, set.distance <= 0 { plan.skippedRows += 1; continue }
            workouts[wi].exercises[ei].sets.append(set)
        }

        // 2. Learn how each exercise name is logged, so custom ones get the right log type.
        var shape: [String: (weight: Bool, reps: Bool, seconds: Bool, distance: Bool)] = [:]
        for w in workouts { for e in w.exercises { for s in e.sets {
            var f = shape[e.name] ?? (false, false, false, false)
            f.weight = f.weight || s.weight > 0; f.reps = f.reps || s.reps > 0
            f.seconds = f.seconds || s.seconds > 0; f.distance = f.distance || s.distance > 0
            shape[e.name] = f
        } } }

        var newCustom: [String: ExerciseInfo] = [:]
        var customSeen = Set<String>()
        func resolve(_ name: String) -> String {
            if let lib = matcher.match(name) {
                plan.matched[name] = lib.name
                return lib.name
            }
            let tidy = ExerciseMatcher.tidy(name)
            if customSeen.insert(name).inserted { plan.custom.append(name) }
            let key = tidy.lowercased()
            if !customNames.contains(key), newCustom[key] == nil {
                let f = shape[name] ?? (true, true, false, false)
                let type: LogType
                if f.distance { type = .distanceDuration }
                else if f.reps { type = matcher.isAssisted(name) ? .assistedBodyweight : (f.weight ? .weightReps : .reps) }
                else if f.seconds { type = .duration }
                else { type = .weightReps }
                newCustom[key] = ExerciseInfo(name: tidy, bodyPart: matcher.bodyPart(name),
                                              equipment: matcher.equipment(name), logType: type)
            }
            return tidy
        }

        // 3. Build workouts.
        // Minute buckets either side, so a copy whose start was saved a few seconds off
        // (another import of the same file, say) still counts as the same workout.
        var taken = Set<Int>()
        for d in existingStarts {
            let m = Int((d.timeIntervalSinceReferenceDate / 60).rounded(.down))
            taken.formUnion([m - 1, m, m + 1])
        }
        for raw in workouts.sorted(by: { $0.date < $1.date }) {
            let sets = raw.exercises.flatMap(\.sets)
            guard !sets.isEmpty else { continue }
            if taken.contains(Int((raw.date.timeIntervalSinceReferenceDate / 60).rounded(.down))) { plan.duplicates += 1; continue }
            var w = Workout(id: stableID(raw.key), name: workoutName(raw.name, raw.date), start: raw.date)
            if let d = raw.duration, d > 0 { w.end = raw.date.addingTimeInterval(d) }
            w.imported = true
            if !raw.note.isEmpty { plan.workoutNotes += 1 }
            for e in raw.exercises where !e.sets.isEmpty {
                var name = resolve(e.name)
                // A bodyweight exercise done with added weight goes to its weighted version.
                if e.sets.contains(where: { $0.weight > 0 }), let lib = lookup(name.lowercased()), lib.type == .reps,
                   let weighted = lookup("weighted " + name.lowercased()) {
                    name = weighted.name
                }
                var entry = ExerciseEntry(name: name, note: e.note)
                entry.sets = e.sets.map { s in
                    let wu = s.weightUnit ?? options.weightUnit
                    let miles = s.distanceUnit.map { $0.hasPrefix("mi") ? true : ($0.hasPrefix("k") || $0 == "m" ? false : options.distanceInMiles) }
                        ?? options.distanceInMiles
                    let metres = s.distanceUnit == "m" ? s.distance : s.distance * (miles ? 1609.344 : 1000)
                    return SetEntry(weightKg: s.weight > 0 ? wu.toKg(s.weight) : nil,
                                    reps: s.reps > 0 ? Int(s.reps.rounded()) : nil,
                                    seconds: s.seconds > 0 ? Int(s.seconds.rounded()) : nil,
                                    distanceM: s.distance > 0 ? metres : nil,
                                    rpe: s.rpe, done: true)
                }
                plan.setCount += entry.sets.count
                w.exercises.append(entry)
            }
            plan.workouts.append(w)
        }
        guard !plan.workouts.isEmpty || plan.duplicates > 0 else { throw CSVImportError.noWorkouts }
        plan.newCustom = newCustom.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return plan
    }

    // MARK: Fields

    private struct Columns {
        var date, workoutName, duration, exercise, setOrder, weight, reps, distance, seconds, notes, workoutNotes, rpe: Int?
        var weightUnit, distanceUnit: Int?

        init(_ header: [String]) {
            let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            func col(_ n: String) -> Int? { names.firstIndex(of: n) }
            date = col("date"); workoutName = col("workout name"); duration = col("duration")
            exercise = col("exercise name"); setOrder = col("set order")
            weight = col("weight"); reps = col("reps"); distance = col("distance"); seconds = col("seconds")
            notes = col("notes"); workoutNotes = col("workout notes"); rpe = col("rpe")
            weightUnit = col("weight unit"); distanceUnit = col("distance unit")
        }
    }

    private static func number(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private static let dateFormats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"]
    private static let formatters: [DateFormatter] = dateFormats.map { f in
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.timeZone = .current
        d.dateFormat = f
        return d
    }

    /// Local time, as the exporting phone showed it.
    static func parseDate(_ s: String) -> Date? {
        for f in formatters { if let d = f.date(from: s) { return d } }
        return nil
    }

    /// "1h 8m", "48m", "1h", "45s", "1:08:00", or plain seconds.
    static func parseDuration(_ s: String) -> TimeInterval? {
        let t = s.lowercased().replacingOccurrences(of: " ", with: "")
        guard !t.isEmpty else { return nil }
        if t.contains(":") {
            let parts = t.split(separator: ":").compactMap { Double($0) }
            return parts.reduce(0) { $0 * 60 + $1 }
        }
        if let secs = Double(t) { return secs }
        var total = 0.0, digits = ""
        for c in t {
            if c.isNumber || c == "." { digits.append(c); continue }
            let n = Double(digits) ?? 0
            switch c {
            case "h": total += n * 3600
            case "m": total += n * 60
            case "s": total += n
            default: break
            }
            digits = ""
        }
        return total > 0 ? total : nil
    }

    /// Notes may carry escaped line breaks ("\n" as two characters).
    private static func cleanNote(_ s: String) -> String {
        s.replacingOccurrences(of: "\\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "Evening Workout" -> "Evening workout" (the app's own default names); others unchanged.
    static func workoutName(_ s: String, _ date: Date) -> String {
        let n = s.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return Workout.defaultName(for: date) }
        let lower = n.lowercased()
        if lower.hasSuffix(" workout"), n.unicodeScalars.allSatisfy(\.isASCII) {
            return n.prefix(1).uppercased() + lower.dropFirst()
        }
        return n
    }

    /// The same row key always gives the same id (two FNV-1a 64-bit hashes), so the
    /// imported workout keeps its id if the file is imported again after a reset.
    static func stableID(_ key: String) -> UUID {
        func fnv(_ seed: UInt64) -> UInt64 {
            var h: UInt64 = 0xcbf29ce484222325 ^ seed
            for b in ("csv-import|" + key).utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
            return h
        }
        let a = fnv(0), b = fnv(0x9E3779B97F4A7C15)
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 { bytes[i] = UInt8(truncatingIfNeeded: a >> (8 * UInt64(i))) }
        for i in 0..<8 { bytes[8 + i] = UInt8(truncatingIfNeeded: b >> (8 * UInt64(i))) }
        bytes[6] = (bytes[6] & 0x0F) | 0x80  // version 8 (custom)
        bytes[8] = (bytes[8] & 0x3F) | 0x80  // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

// MARK: - Exercise names

/// Matches names like "Bench Press (Barbell)" or "Lat Pulldown (Single Arm)" to the library.
struct ExerciseMatcher {
    let lookup: (String) -> ExerciseInfo?

    /// Names whose library counterpart has a different wording. Keys are normalised
    /// (lower case, hyphens as spaces, single spaces).
    static let overrides: [String: String] = [
        "incline bench press (dumbbell)": "Incline dumbbell press",
        "decline bench press (dumbbell)": "Decline dumbbell press",
        "chest dip (assisted)": "Assisted dip",
        "overhead press (dumbbell)": "Standing dumbbell press",
        "seated overhead press (dumbbell)": "Dumbbell shoulder press",
        "shoulder press (dumbbell)": "Dumbbell shoulder press",
        "overhead press (smith machine)": "Smith machine shoulder press",
        "reverse fly (machine)": "Reverse pec deck",
        "reverse fly (cable)": "Cable rear delt fly",
        "reverse fly (dumbbell)": "Rear delt fly",
        "bent over row (dumbbell)": "Bent-over dumbbell row",
        "bent over one arm row (dumbbell)": "Dumbbell row",
        "incline row (dumbbell)": "Chest-supported dumbbell row",
        "seated row (machine)": "Chest-supported row",
        "preacher curl (barbell)": "Preacher curl",
        "preacher curl (dumbbell)": "Dumbbell preacher curl",
        "preacher curl (machine)": "Machine preacher curl",
        "bicep curl (barbell)": "Barbell curl",
        "bicep curl (dumbbell)": "Bicep curl",
        "bicep curl (cable)": "Cable curl",
        "hammer curl (dumbbell)": "Hammer curl",
        "triceps pushdown (cable straight bar)": "Tricep pushdown",
        "triceps pushdown": "Tricep pushdown",
        "triceps extension (dumbbell)": "Overhead tricep extension",
        "skullcrusher (barbell)": "Skull crusher",
        "skullcrusher (dumbbell)": "Dumbbell skull crusher",
        "incline chest press machine": "Incline chest press",
        "knee raise (captain's chair)": "Captain's chair leg raise",
        "chest fly (dumbbell)": "Dumbbell fly",
        "chest fly (machine)": "Pec deck",
        "goblet squat (kettlebell)": "Kettlebell goblet squat",
        "calf raise (machine)": "Calf raise",
        "seated calf raise (machine)": "Seated calf raise",
        "leg press (machine)": "Leg press",
        "leg extension (machine)": "Leg extension",
        "lunge (bodyweight)": "Bodyweight lunge",
        "squat (bodyweight)": "Bodyweight squat",
        "squat (smith machine)": "Smith machine squat",
        "bench press (smith machine)": "Smith machine bench press",
        "running (treadmill)": "Treadmill",
        "cycling (indoor)": "Stationary bike",
        "rowing (machine)": "Rowing machine",
        "chin up": "Chin-up",
        "chin up (assisted)": "Assisted chin-up",
    ]

    /// Equipment words in brackets -> the library's equipment. Words that are not
    /// equipment ("Assisted", "Single Arm") change the name instead.
    private static let equipmentWords: [String: Equipment] = [
        "barbell": .barbell, "dumbbell": .dumbbell, "machine": .machine, "cable": .cable,
        "band": .band, "smith machine": .smithMachine, "kettlebell": .kettlebell,
        "bodyweight": .bodyweight, "ez bar": .ezBar, "trap bar": .trapBar,
    ]

    static func normalise(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// ("bench press", "barbell") from "Bench Press (Barbell)".
    static func split(_ name: String) -> (base: String, bracket: String?) {
        let n = normalise(name)
        guard n.hasSuffix(")"), let open = n.lastIndex(of: "(") else { return (n, nil) }
        let base = n[..<open].trimmingCharacters(in: .whitespaces)
        let inner = n[n.index(after: open)..<n.index(before: n.endIndex)].trimmingCharacters(in: .whitespaces)
        return (base, inner.isEmpty ? nil : inner)
    }

    /// Library lookup that also tries the name with spaces for hyphens ("pull up" vs "pull-up").
    private func find(_ key: String) -> ExerciseInfo? {
        lookup(key) ?? hyphenated[key].flatMap(lookup)
    }

    /// Normalised name or alias -> the original lower-cased key the lookup accepts.
    private let hyphenated: [String: String]

    init(lookup: @escaping (String) -> ExerciseInfo?, keys: [String] = Library.byKey.keys.map { $0 }) {
        self.lookup = lookup
        var map: [String: String] = [:]
        for k in keys { map[Self.normalise(k)] = k }
        hyphenated = map
    }

    func match(_ name: String) -> ExerciseInfo? {
        let full = Self.normalise(name)
        if let o = Self.overrides[full] { return lookup(o.lowercased()) }
        let (base, bracket) = Self.split(name)
        guard let bracket else { return find(full) }

        let candidates: [String]
        var want: Equipment? = nil
        switch bracket {
        case "assisted": candidates = ["assisted " + base]
        case "single arm": candidates = ["single arm " + base]
        case "weighted": candidates = ["weighted " + base]
        default:
            guard let eq = Self.equipmentWords[bracket] else { return nil }  // e.g. "plate loaded": keep separate
            want = eq
            candidates = [full, bracket + " " + base, base + " " + bracket, base]
        }
        let hits = candidates.compactMap(find)
        guard let want else { return hits.first }
        // Only accept a match on the same equipment, so "Hip thrust (bodyweight)" doesn't
        // merge into the barbell lift. Cable or machine names in brackets may already say so.
        return hits.first { $0.equipment == want }
    }

    func isAssisted(_ name: String) -> Bool { Self.split(name).bracket == "assisted" || Self.normalise(name).contains("assisted") }

    func equipment(_ name: String) -> Equipment? {
        Self.split(name).bracket.flatMap { Self.equipmentWords[$0] }
            ?? (Self.split(name).bracket == "plate loaded" ? .machine : nil)
    }

    /// Body part of the closest library exercise, else a guess from words in the name.
    func bodyPart(_ name: String) -> BodyPart? {
        let base = Self.split(name).base
        if let e = find(base), let bp = e.bodyPart { return bp }
        let words: [(String, BodyPart)] = [
            ("crunch", .core), ("plank", .core), ("twist", .core), ("raise", .shoulders), ("hollow", .core), ("ab", .core),
            ("leg", .legs), ("squat", .legs), ("lunge", .legs), ("glute", .legs), ("hip", .legs), ("calf", .legs),
            ("row", .back), ("pulldown", .back), ("pull up", .back), ("chin", .back),
            ("bench", .chest), ("chest", .chest), ("fly", .chest), ("dip", .chest),
            ("shoulder", .shoulders), ("overhead", .shoulders), ("lateral", .shoulders),
            ("curl", .arms), ("tricep", .arms), ("bicep", .arms),
            ("run", .cardio), ("sprint", .cardio), ("cardio", .cardio), ("cycl", .cardio), ("aerobic", .cardio),
            ("boxing", .cardio), ("推肩", .shoulders), ("卧推", .chest), ("深蹲", .legs), ("划船", .back),
        ]
        let n = Self.normalise(name)
        return words.first { n.contains($0.0) }?.1
    }

    /// "Glute Kickback (Machine)" -> "Glute kickback (machine)"; non-Latin names unchanged.
    static func tidy(_ name: String) -> String {
        let n = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard n.unicodeScalars.allSatisfy(\.isASCII), let first = n.first else { return n }
        return first.uppercased() + n.dropFirst().lowercased()
    }
}

// MARK: - CSV

enum CSV {
    /// RFC 4180: commas, double-quoted fields with "" escapes and line breaks inside quotes.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = nil
        func next() -> Unicode.Scalar? {
            if let p = pending { pending = nil; return p }
            return chars.next()
        }
        while let c = next() {
            if quoted {
                if c == "\"" {
                    if let n = next() {
                        if n == "\"" { field.unicodeScalars.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else {
                    field.unicodeScalars.append(c)
                }
                continue
            }
            switch c {
            case "\"": quoted = true
            case ",": row.append(field); field = ""
            case "\r":
                if let n = next(), n != "\n" { pending = n }
                fallthrough
            case "\n":
                row.append(field); field = ""
                if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                row = []
            case "\u{FEFF}" where rows.isEmpty && row.isEmpty && field.isEmpty: break  // byte-order mark
            default: field.unicodeScalars.append(c)
            }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}
