import Foundation

/// What Progress measures an exercise by (design D05). Values are kept in stored units (kg, metres,
/// seconds, reps) and turned into the shown unit and rounded only for display. A session that has
/// no such value gives nil, never 0.
enum ProgressMetric: String, Hashable, Identifiable {
    case totalReps, e1RM, heaviest, volume, bestSet, longest, furthest, added, assistance

    var id: String { rawValue }

    /// The choices for an exercise, the default first. A lift never done with a weight
    /// (or, for bodyweight exercises, an added one) has only its reps.
    static func options(_ type: LogType, _ sessions: [ExerciseSession]) -> [ProgressMetric] {
        switch type {
        case .weightReps:
            sessions.contains { heaviest.best(in: $0) != nil } ? [.totalReps, .e1RM, .heaviest, .volume] : [.totalReps]
        case .reps: [.bestSet]
        case .duration: [.longest]
        case .distanceDuration: [.furthest]
        case .weightedBodyweight:
            sessions.contains { heaviest.best(in: $0) != nil } ? [.added] : [.totalReps]
        case .assistedBodyweight: [.assistance]
        }
    }

    var title: String {
        switch self {
        case .totalReps: "Total reps"
        case .e1RM: "Estimated 1RM"
        case .heaviest: "Heaviest weight"
        case .volume: "Volume"
        case .bestSet: "Best set"
        case .longest: "Longest time"
        case .furthest: "Furthest distance"
        case .added: "Heaviest added"
        case .assistance: "Least assistance"
        }
    }

    /// What a session without a value is missing: "Dec 12 has no estimate."
    var missing: String {
        switch self {
        case .totalReps, .bestSet: "reps"
        case .e1RM: "estimate"
        case .heaviest, .volume: "weight"
        case .longest: "time"
        case .furthest: "distance"
        case .added: "added weight"
        case .assistance: "assistance"
        }
    }

    /// The session's value and, where one set holds it, that set.
    func best(in s: ExerciseSession) -> (value: Double, set: SetEntry?)? {
        func top(_ value: (SetEntry) -> Double?) -> (Double, SetEntry?)? {
            var out: (value: Double, set: SetEntry)?
            for set in s.sets {
                guard let v = value(set) else { continue }
                // Same value: the set with more reps.
                if let o = out, v < o.value || (v == o.value && (set.reps ?? 0) <= (o.set.reps ?? 0)) { continue }
                out = (v, set)
            }
            return out.map { ($0.value, $0.set) }
        }
        func positive(_ v: Double?) -> Double? { v.flatMap { $0 > 0 ? $0 : nil } }
        switch self {
        case .totalReps:
            let n = s.sets.compactMap(\.reps).reduce(0, +)
            return n > 0 ? (Double(n), nil) : nil
        case .e1RM: return top(RecordIndex.e1RM)
        case .heaviest: return top { positive($0.weightKg) }
        case .volume: return positive(Lift.volume(s.sets)).map { ($0, nil) }
        case .bestSet: return top { positive($0.reps.map(Double.init)) }
        case .longest: return top { positive($0.seconds.map(Double.init)) }
        case .furthest: return top { positive($0.distanceM) }
        case .added: return top(\.weightKg)
        case .assistance:
            // Less help is better, so the lowest wins. A set without a weight is unknown, not "no help".
            return top { s in (s.reps ?? 0) > 0 ? s.weightKg.map { -$0 } : nil }.map { (-$0.0, $0.1) }
        }
    }

    /// In the shown unit, at the precision shown. The chart plots this too.
    func shown(_ v: Double, _ unit: WeightUnit) -> Double {
        switch self {
        case .totalReps, .bestSet, .longest: v
        case .e1RM, .volume: unit.fromKg(v).rounded()
        case .heaviest, .added, .assistance: (unit.fromKg(v) * 100).rounded() / 100
        case .furthest: (unit.fromMetres(v) * 100).rounded() / 100
        }
    }

    /// "21 reps", "158 lb", "1:30", "30 lb assist", from a `shown` value.
    func text(_ v: Double, _ unit: WeightUnit) -> String {
        switch self {
        case .totalReps, .bestSet: v == 1 ? "1 rep" : "\(tick(v)) reps"
        case .e1RM, .heaviest, .volume: "\(tick(v)) \(unit.rawValue)"
        case .longest: tick(v)
        case .furthest: "\(tick(v)) \(unit.distanceLabel)"
        case .added: "\(tick(v)) \(unit.rawValue) added"
        case .assistance: "\(tick(v)) \(unit.rawValue) assist"
        }
    }

    /// The bare number, for the axis.
    func tick(_ v: Double) -> String { self == .longest ? Fmt.elapsed(v) : Fmt.number(v) }
}

enum ProgressRange: String, CaseIterable {
    case month = "1M", quarter = "3M", year = "1Y", all = "All"

    /// From this day a month (three, a year) ago, that day included, to the end of today.
    func contains(_ d: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        let from: Date? = switch self {
        case .month: calendar.date(byAdding: .month, value: -1, to: today)
        case .quarter: calendar.date(byAdding: .month, value: -3, to: today)
        case .year: calendar.date(byAdding: .year, value: -1, to: today)
        case .all: nil
        }
        guard let from, let end = calendar.date(byAdding: .day, value: 1, to: today) else { return true }
        return d >= from && d < end
    }
}

/// One exercise over a period by one metric: everything the Exercises page says, decided here so
/// that the point, the number, the caption and "View workout" always speak of the same workout.
struct ProgressTrend {
    /// One session. Two on the same day are two rows, told apart by their time.
    struct Row: Identifiable {
        var id: UUID { session.workoutID }
        var session: ExerciseSession
        /// In the shown unit; nil when the session has nothing to measure.
        var value: Double?
        var set: SetEntry?
        var sharesDay: Bool

        var label: String { sharesDay ? time : ProgressTrend.day(session.date) }
        var time: String { session.date.formatted(date: .omitted, time: .shortened) }
        /// The day, with the time when the day has more than one session.
        var fullLabel: String { sharesDay ? "\(ProgressTrend.day(session.date)) · \(time)" : label }
    }

    let metric: ProgressMetric
    let unit: WeightUnit
    /// Every session in the period, oldest first.
    let rows: [Row]
    /// Those with a value, the ones drawn.
    let points: [Row]
    /// The point the page speaks of: the chosen session, else the newest with a value.
    let selected: Row?
    /// Said when the chosen (or newest) session has no value and another stands in.
    let note: String?
    /// "+1": more reps than the time before, with the same weight and number of sets.
    private(set) var gain: String?
    /// "5 lb less assistance · 6 reps each time".
    private(set) var lessAssistance: String?

    /// - Parameters:
    ///   - all: every session of the exercise, oldest first.
    ///   - picked: the chosen workout; kept by the caller even while it has no value here.
    ///   - lastTime: which earlier session counts as the time before (Settings).
    init(_ all: [ExerciseSession], metric: ProgressMetric, range: ProgressRange, unit: WeightUnit,
         picked: UUID? = nil, lastTime: LastTimeMode = .any, now: Date = .now, calendar: Calendar = .current) {
        self.metric = metric
        self.unit = unit
        let inRange = all.filter { range.contains($0.date, now: now, calendar: calendar) }
        let perDay = Dictionary(grouping: inRange) { calendar.startOfDay(for: $0.date) }
        rows = inRange.map { s in
            let best = metric.best(in: s)
            return Row(session: s, value: best.map { metric.shown($0.value, unit) }, set: best?.set,
                       sharesDay: (perDay[calendar.startOfDay(for: s.date)]?.count ?? 0) > 1)
        }
        points = rows.filter { $0.value != nil }
        let wanted = rows.first { $0.id == picked } ?? rows.last
        let shown = points.first { $0.id == wanted?.id } ?? points.last
        selected = shown
        if let wanted, let shown, wanted.id != shown.id {
            note = "\(wanted.fullLabel) has no \(metric.missing). Showing \(shown.fullLabel)."
        } else {
            note = nil
        }
        // Only the newest point is compared, with the session just before it.
        guard let shown, shown.id == all.last?.workoutID, let before = all.dropLast().last(where: {
            lastTime == .any || $0.workoutName.caseInsensitiveCompare(shown.session.workoutName) == .orderedSame
        }) else { return }
        compare(shown, with: before)
    }

    private mutating func compare(_ now: Row, with before: ExerciseSession) {
        switch metric {
        case .totalReps:
            guard let load = Self.sameWeight(now.session.sets), let was = Self.sameWeight(before.sets), abs(load - was) < 0.01,
                  now.session.sets.count == before.sets.count,
                  let a = metric.best(in: now.session)?.value, let b = metric.best(in: before)?.value, a > b else { return }
            gain = "+\(Fmt.number(a - b))"
        case .assistance:
            guard let set = now.set, let a = now.value, let old = metric.best(in: before), let r = set.reps,
                  r == old.set?.reps else { return }
            let less = metric.shown(old.value, unit) - a
            guard less > 0.001 else { return }
            lessAssistance = "\(Fmt.number(less)) \(unit.rawValue) less assistance · \(r == 1 ? "1 rep" : "\(r) reps") each time"
        default: return
        }
    }

    // MARK: Text

    func valueText(_ r: Row) -> String? { r.value.map { metric.text($0, unit) } }

    /// Where the value comes from: the set, the load, the other total.
    func detail(_ r: Row) -> String {
        let sets = r.session.sets
        let count = sets.count == 1 ? "1 set" : "\(sets.count) sets"
        func reps(_ n: Int?) -> String? { n.map { $0 == 1 ? "1 rep" : "\($0) reps" } }
        switch metric {
        case .totalReps: return load(sets) ?? count
        case .e1RM, .heaviest:
            // Without a value, the heaviest set says why ("135 lb × 12").
            let set = r.set ?? ProgressMetric.heaviest.best(in: r.session)?.set ?? sets.first
            return set.map { Lift.text($0, .weightReps, unit) } ?? count
        case .volume:
            guard let first = sets.first, Self.sameWeight(sets) != nil, sets.allSatisfy({ $0.reps == first.reps }) else { return count }
            return "\(Lift.text(first, .weightReps, unit)) · \(count)"
        case .bestSet: return ProgressMetric.totalReps.best(in: r.session).map { "\(Fmt.number($0.value)) total" } ?? count
        case .longest: return count
        case .furthest: return r.set?.seconds.map { Fmt.elapsed(Double($0)) } ?? count
        case .added, .assistance: return reps(r.set?.reps ?? sets.compactMap(\.reps).max()) ?? count
        }
    }

    /// Under the big number.
    func caption(_ r: Row) -> String {
        guard metric == .totalReps else { return "\(r.fullLabel) · \(detail(r))" }
        let n = r.session.sets.count
        return [load(r.session.sets), n == 1 ? "1 set" : "\(n) sets"].compactMap { $0 }.joined(separator: " · ") + "  /  " + r.fullLabel
    }

    /// "135 lb", or "115–135 lb". Nil when a set has no weight.
    private func load(_ sets: [SetEntry]) -> String? {
        let kg = sets.compactMap(\.weightKg).filter { $0 > 0 }
        guard kg.count == sets.count, let lo = kg.min(), let hi = kg.max() else { return nil }
        let a = Fmt.number(unit.fromKg(lo)), b = Fmt.number(unit.fromKg(hi))
        return a == b ? "\(b) \(unit.rawValue)" : "\(a)–\(b) \(unit.rawValue)"
    }

    /// The one weight every set was done with, or nil.
    private static func sameWeight(_ sets: [SetEntry]) -> Double? {
        guard let first = sets.first?.weightKg, first > 0,
              sets.allSatisfy({ $0.weightKg.map { abs($0 - first) < 0.01 } ?? false }) else { return nil }
        return first
    }

    /// "Dec 12", with the year when it isn't this one.
    static func day(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
            ? Fmt.dayMonth(d) : d.formatted(.dateTime.day().month(.abbreviated).year())
    }

    // MARK: Chart

    /// Three axis values, lowest first (design section 06): the step is half the spread plus one,
    /// counted in the smallest decimal the values use, with the spare room at the top. Never below 0.
    static func axis(_ values: [Double]) -> [Double] {
        guard let lo = values.min(), let hi = values.max() else { return [] }
        let scale = [1.0, 10, 100].first { s in values.allSatisfy { abs($0 * s - ($0 * s).rounded()) < 1e-6 } } ?? 100
        let low = (lo * scale).rounded(), high = (hi * scale).rounded()
        let step = low == high ? 1 : max(1, ((high - low) / 2).rounded(.up) + 1)
        let top = high + ((2 * step - (high - low)) / 2).rounded(.up)
        let bottom = max(0, top - 2 * step)
        return [bottom, bottom + step, bottom + 2 * step].map { $0 / scale }
    }

    /// Which of the labels under the points fit: the selected one, the ends, then the rest in order.
    static func visibleLabels(centers: [Double], widths: [Double], selected: Int?, gap: Double = 6) -> Set<Int> {
        guard !centers.isEmpty else { return [] }
        var shown: Set<Int> = []
        for i in [selected, centers.count - 1, 0].compactMap({ $0 }) + Array(centers.indices)
        where shown.allSatisfy({ $0 == i || abs(centers[$0] - centers[i]) >= (widths[$0] + widths[i]) / 2 + gap }) {
            shown.insert(i)
        }
        return shown
    }

    /// The point nearest to `x`; halfway between two, the newer.
    static func nearest(_ x: Double, in xs: [Double]) -> Int? {
        xs.indices.min { a, b in
            let da = abs(xs[a] - x), db = abs(xs[b] - x)
            return da != db ? da < db : a > b
        }
    }
}

/// An exercise with something logged, for the picker in Progress.
struct TrainedExercise: Identifiable, Equatable {
    /// `ExerciseKey`.
    var id: String
    var name: String
    var sessions: Int
    var last: Date
}

extension Store {
    /// Exercises with logged sets, most sessions first.
    var trainedExercises: [TrainedExercise] {
        stats.sessions.compactMap { key, all in
            all.last.map { TrainedExercise(id: key, name: $0.exerciseName, sessions: all.count, last: $0.date) }
        }
        .sorted { a, b in
            if a.sessions != b.sessions { return a.sessions > b.sessions }
            if a.last != b.last { return a.last > b.last }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    /// The first exercise of the newest workout with logged sets: what Progress opens on.
    var latestExercise: String? {
        finished.filter { $0.doneSetCount > 0 }.max { $0.start < $1.start }?
            .exercises.first { $0.sets.contains(where: \.done) }?.name
    }

    /// Every time the exercise was done, oldest first.
    func sessions(_ name: String) -> [ExerciseSession] { stats.sessions[exerciseKey(name)] ?? [] }
}
