import SwiftUI

/// Dashboard tab: this week at a glance, a 12-week trend, where the sets went in the last
/// 30 days, and the latest records.
struct DashboardTab: View {
    @Environment(Store.self) private var store
    @State private var metric: WeekMetric = .workouts

    enum WeekMetric: Hashable { case workouts, volume, sets }

    var body: some View {
        let unit = store.settings.unit
        let weeks = store.weekSummaries(12)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Dashboard")
                    .padding(.top, 16)
                    .padding(.horizontal, 24)
                if store.finished.isEmpty {
                    emptyState.padding(.horizontal, 24)
                } else {
                    thisWeek(weeks, unit: unit)
                        .padding(.top, 18)
                    trend(weeks, unit: unit)
                        .padding(.top, 30)
                    bodyParts
                        .padding(.top, 30)
                    records(unit: unit)
                        .padding(.top, 30)
                }
            }
            // Full width even when only the short empty state is showing, so the title
            // keeps its 24 pt margin instead of drifting to the centre.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .dialBackground()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing here yet")
                .font(.display(19))
                .foregroundStyle(Color.tallyInk)
            Text("Finish a workout and this page shows your week, your last 12 weeks and your latest records.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
                .fixedSize(horizontal: false, vertical: true)
            Button { store.tab = .workout } label: {
                PillLabel(text: "Go to Workout", selected: true, height: 44)
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .padding(.top, 28)
    }

    // MARK: This week

    private func thisWeek(_ weeks: [WeekSummary], unit: WeightUnit) -> some View {
        let now = weeks.last ?? WeekSummary(start: .now)
        let last = weeks.dropLast().last ?? WeekSummary(start: .now)
        let streak = store.weekStreak
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "This week", trailing: streak > 1 ? "\(streak)-week streak" : nil)
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    StatBlock(value: "\(now.workouts)", label: now.workouts == 1 ? "workout" : "workouts")
                    StatBlock(value: Self.compact(unit.fromKg(now.volumeKg)), label: "\(unit.rawValue) lifted")
                    StatBlock(value: "\(now.sets)", label: "sets")
                }
                Hairline()
                Text("Last week  \(last.workouts) · \(Self.compact(unit.fromKg(last.volumeKg))) \(unit.rawValue) · \(last.sets) sets")
                    .font(.text(13).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    // MARK: 12-week trend

    private func trend(_ weeks: [WeekSummary], unit: WeightUnit) -> some View {
        let values: [Double] = weeks.map {
            switch metric {
            case .workouts: Double($0.workouts)
            case .volume: unit.fromKg($0.volumeKg)
            case .sets: Double($0.sets)
            }
        }
        let top = max(values.max() ?? 1, 1)
        // Average over finished weeks since the first trained one, so a new user isn't diluted
        // by empty weeks before they started.
        let past = values.dropLast().drop { $0 == 0 }
        let avg = past.isEmpty ? 0 : past.reduce(0, +) / Double(past.count)
        let fmt: (Double) -> String = { metric == .volume ? Self.compact($0) : Fmt.number($0.rounded()) }
        let avgText = metric == .volume ? Self.compact(avg) : Fmt.number((avg * 10).rounded() / 10)
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "Last 12 weeks", trailing: past.isEmpty ? nil : "Avg \(avgText) / wk")
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            CapsuleSegments(options: [(WeekMetric.workouts, "Workouts"), (.volume, "Volume"), (.sets, "Sets")],
                            selection: $metric, height: 36)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        let current = i == values.count - 1
                        Capsule()
                            .fill(current && v > 0 ? Color.tallyAccent
                                  : v == 0 ? Color.tallyTickMinor : Color.tallyInk)
                            .shadow(color: current && v > 0 ? Color.tallyAccent.opacity(0.5) : .clear, radius: 6)
                            .frame(width: 8, height: v == 0 ? 8 : max(12, CGFloat(v / top) * 96))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 96, alignment: .bottom)
                .animation(.snappy(duration: 0.25), value: metric)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Last 12 weeks: \(values.map(fmt).joined(separator: ", "))")
                HStack {
                    Text("12 weeks ago")
                    Spacer()
                    Text("This week · \(fmt(values.last ?? 0))")
                        .foregroundStyle(Color.tallyInk)
                }
                .font(.text(12).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    // MARK: Body parts

    @ViewBuilder
    private var bodyParts: some View {
        let split = store.bodyPartSets(days: 30)
        if let top = split.first?.sets {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(text: "Sets by body part", trailing: "30 days")
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                VStack(spacing: 12) {
                    ForEach(split, id: \.part) { row in
                        HStack(spacing: 12) {
                            Text(row.part.rawValue)
                                .font(.text(14, .medium))
                                .foregroundStyle(Color.tallyInk)
                                .lineLimit(1)
                                .frame(width: 80, alignment: .leading)
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.tallyHairline)
                                    Capsule().fill(Color.tallyInk)
                                        .frame(width: max(8, g.size.width * CGFloat(row.sets) / CGFloat(top)))
                                }
                            }
                            .frame(height: 8)
                            Text("\(row.sets)")
                                .font(.text(14, .semibold).monospacedDigit())
                                .foregroundStyle(Color.tallyInk)
                                .frame(width: 32, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(row.part.rawValue), \(row.sets) sets")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: Records

    @ViewBuilder
    private func records(unit: WeightUnit) -> some View {
        let rows = store.recentRecords(limit: 5)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(text: "Recent records")
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { Hairline() }
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(Fmt.dayMonth(r.date))
                                .font(.text(15))
                                .foregroundStyle(Color.tallyMuted)
                                .frame(width: 56, alignment: .leading)
                            Text(r.name)
                                .font(.text(15, .semibold))
                                .foregroundStyle(Color.tallyInk)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(Lift.text(r.entry, r.type, unit, compact: true))
                                .font(.text(15, .semibold).monospacedDigit())
                                .foregroundStyle(Color.tallyAccent)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 20)
                        .frame(minHeight: 52)
                        .accessibilityElement(children: .combine)
                    }
                }
                .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
            }
        }
    }

    /// 940 -> "940", 9840 -> "9,840", 11215 -> "11.2k"
    static func compact(_ v: Double) -> String {
        v >= 10_000 ? String(format: "%.1fk", v / 1000) : Fmt.grouped(v)
    }
}

// MARK: - Data

struct WeekSummary {
    var start: Date
    var workouts = 0
    var sets = 0
    var volumeKg = 0.0
}

struct RecordRow: Identifiable {
    var id: UUID { entry.id }
    var name: String
    var date: Date
    var entry: SetEntry
    var type: LogType
}

extension Store {
    /// One summary per Monday-start week, oldest first, ending with the current week.
    func weekSummaries(_ weeks: Int) -> [WeekSummary] {
        let cal = Calendar.mondayFirst
        let thisWeek = cal.startOfWeek(.now)
        var out = (0..<weeks).map { i in
            WeekSummary(start: cal.date(byAdding: .weekOfYear, value: i - weeks + 1, to: thisWeek) ?? thisWeek)
        }
        for w in finished {
            guard let diff = cal.dateComponents([.weekOfYear], from: cal.startOfWeek(w.start), to: thisWeek).weekOfYear,
                  diff >= 0, diff < weeks else { continue }
            let i = weeks - 1 - diff
            out[i].workouts += 1
            out[i].sets += w.exercises.reduce(0) { $0 + $1.sets.filter(\.done).count }
            out[i].volumeKg += volumeKg(w)
        }
        return out
    }

    /// Weeks in a row with at least one workout, counting back from this week
    /// (or from last week, while this week is still empty).
    var weekStreak: Int {
        let counts = weeklyCounts(104)
        var i = counts.count - 1
        if counts[i] == 0 { i -= 1 }
        var n = 0
        while i >= 0, counts[i] > 0 { n += 1; i -= 1 }
        return n
    }

    /// Done sets per body part over the last `days` days, most first.
    func bodyPartSets(days: Int) -> [(part: BodyPart, sets: Int)] {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        var tally: [BodyPart: Int] = [:]
        for w in finished where w.start >= since {
            for e in w.exercises {
                let n = e.sets.filter(\.done).count
                if n > 0 { tally[info(e.name)?.bodyPart ?? .other, default: 0] += n }
            }
        }
        // Ties break by name so equal rows don't swap places between launches.
        return tally.map { ($0.key, $0.value) }
            .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.part.rawValue < $1.part.rawValue }
    }

    /// The newest record-setting sets, newest first.
    func recentRecords(limit: Int) -> [RecordRow] {
        var rows: [RecordRow] = []
        for w in historyNewestFirst {
            guard let ids = stats.prSets[w.id] else { continue }
            for e in w.exercises {
                for s in e.sets where ids.contains(s.id) {
                    rows.append(RecordRow(name: e.name, date: w.start, entry: s, type: logType(e.name)))
                }
            }
            if rows.count >= limit { break }
        }
        return Array(rows.prefix(limit))
    }
}
