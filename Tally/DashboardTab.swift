import SwiftUI

/// Dashboard tab, built from widgets: a personal greeting, this week at a glance, workouts per
/// week against the weekly goal, where the sets went in the last 30 days, and the latest records.
struct DashboardTab: View {
    @Environment(Store.self) private var store
    @State private var showSettings = false

    var body: some View {
        let unit = store.settings.unit
        let weeks = store.weekSummaries(8)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.top, 8)
                    .padding(.horizontal, 24)
                if store.finished.isEmpty {
                    emptyState.padding(.horizontal, 24)
                } else {
                    thisWeek(weeks, unit: unit)
                        .padding(.top, 26)
                    perWeek(weeks)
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
        .sheet(isPresented: $showSettings) { SettingsSheet() }
    }

    // MARK: Greeting

    private var header: some View {
        let g = store.greeting()
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(g.kicker)
                    .font(.text(14))
                    .foregroundStyle(Color.tallyMuted)
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.tallyInk)
                        .frame(width: 44, height: 44)
                        .raised(Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Settings")
                .padding(.trailing, -8)
            }
            // One line when it fits; long names wrap to two rather than shrink.
            ViewThatFits(in: .horizontal) {
                greetingTitle(g.title).lineLimit(1)
                greetingTitle(g.title).lineLimit(2)
            }
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
            if !g.lines.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(g.lines.enumerated()), id: \.offset) { i, line in
                        Text(line)
                            .font(.text(16, i == 0 ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(i == 0 ? Color.tallyInk : Color.tallyMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func greetingTitle(_ text: String) -> some View {
        Text(text)
            .font(.display(34, .bold))
            .tracking(-1)
            .foregroundStyle(Color.tallyInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing here yet")
                .font(.display(19))
                .foregroundStyle(Color.tallyInk)
            Text("Finish a workout and this page shows your week, your workouts against your weekly goal, and your latest records.")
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

    // MARK: Workouts per week

    private func perWeek(_ weeks: [WeekSummary]) -> some View {
        @Bindable var store = store
        let goal = store.settings.weeklyGoal
        let counts = weeks.map(\.workouts)
        let top = Double(max(counts.max() ?? 0, goal) + 1)
        let chartHeight: CGFloat = 112
        // Finished weeks since the first trained one, so a new user isn't marked down for
        // weeks before they started.
        let past = counts.dropLast().drop { $0 == 0 }
        let met = past.filter { $0 >= goal }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                SectionLabel(text: "Workouts per week")
                Menu {
                    Picker("Weekly goal", selection: $store.settings.weeklyGoal) {
                        ForEach(1...7, id: \.self) { n in Text("\(n) per week").tag(n) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Goal \(goal)")
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .font(.text(13, .semibold).monospacedDigit())
                    .foregroundStyle(Color.tallyInk)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Weekly goal, \(goal) workouts")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 2)
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(counts.enumerated()), id: \.offset) { i, n in
                        let current = i == counts.count - 1
                        Capsule()
                            .fill(n == 0 ? Color.tallyTickMinor
                                  : current ? Color.tallyAccent
                                  : n >= goal ? Color.tallyInk : Color.tallyTickMinor)
                            .shadow(color: current && n > 0 ? Color.tallyAccent.opacity(0.5) : .clear, radius: 6)
                            .frame(width: 10, height: n == 0 ? 10 : max(14, CGFloat(Double(n) / top) * chartHeight))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: chartHeight, alignment: .bottom)
                .overlay(alignment: .bottom) {
                    // Goal line, dashed in ink so the accent stays on this week's bar.
                    let y = CGFloat(Double(goal) / top) * chartHeight
                    ZStack(alignment: .trailing) {
                        Line()
                            .stroke(Color.tallyInk.opacity(0.45),
                                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
                            .frame(height: 1.5)
                    }
                    .padding(.bottom, y)
                    .allowsHitTesting(false)
                }
                .animation(.snappy(duration: 0.25), value: goal)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Workouts per week, last 8 weeks: \(counts.map(String.init).joined(separator: ", ")). Goal \(goal).")
                HStack(spacing: 0) {
                    ForEach(Array(weeks.enumerated()), id: \.offset) { i, w in
                        Text(Self.weekLabel(w.start))
                            .font(.text(11, i == weeks.count - 1 ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(i == weeks.count - 1 ? Color.tallyInk : Color.tallyMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.top, 18)
            .padding(.bottom, 14)
            .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
            if !past.isEmpty {
                Text("Goal met in \(met) of the last \(past.count) \(past.count == 1 ? "week" : "weeks")")
                    .font(.text(13).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
            }
        }
    }

    /// "11/30": month/day, short enough for eight columns.
    static func weekLabel(_ d: Date) -> String {
        d.formatted(.dateTime.month(.defaultDigits).day())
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

/// A horizontal line across the middle of its frame, for the dashed goal line.
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

// MARK: - Greeting

struct DashboardGreeting {
    /// "Good evening · Sunday 6 December"
    var kicker: String
    /// "Welcome back, Mu" or, with no name set, "Welcome back".
    var title: String
    /// At most two lines, the most relevant first: goal progress, then one personal fact.
    var lines: [String]
}

extension Store {
    func greeting(now: Date = .now) -> DashboardGreeting {
        let cal = Calendar.mondayFirst
        let hour = cal.component(.hour, from: now)
        let part = switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
        let kicker = "\(part) · \(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))"
        let name = settings.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let hello = finished.isEmpty ? "Welcome" : "Welcome back"
        let title = name.isEmpty ? hello : "\(hello), \(name)"

        guard let last = historyNewestFirst.first else {
            return DashboardGreeting(kicker: kicker, title: title,
                                     lines: ["Your first workout starts everything on this page."])
        }

        // 1. Progress toward this week's goal.
        let goal = settings.weeklyGoal
        let done = weekSummaries(1).first?.workouts ?? 0
        let weekEnd = cal.date(byAdding: .day, value: 7, to: cal.startOfWeek(now)) ?? now
        let daysLeft = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: weekEnd).day ?? 1)
        let goalLine: String
        if done >= goal {
            goalLine = done > goal ? "Goal beaten: \(done) of \(goal) this week." : "Goal met: \(done) of \(goal) this week."
        } else {
            let left = goal - done
            let days = daysLeft == 1 ? "week ends today" : "\(daysLeft) days left"
            goalLine = "\(done) of \(goal) this week. \(left) to go, \(days)."
        }

        // 2. The most personal fact: a fresh record, a long gap, or the streak.
        var second: String?
        let sinceLast = cal.dateComponents([.day], from: cal.startOfDay(for: last.start), to: cal.startOfDay(for: now)).day ?? 0
        if let pr = recentRecords(limit: 1).first,
           let age = cal.dateComponents([.day], from: cal.startOfDay(for: pr.date), to: cal.startOfDay(for: now)).day,
           age <= 3 {
            let when = age == 0 ? "today" : age == 1 ? "yesterday" : "on \(pr.date.formatted(.dateTime.weekday(.wide)))"
            second = "New best on \(pr.name) \(when): \(Lift.text(pr.entry, pr.type, settings.unit, compact: true))."
        } else if sinceLast >= 4 {
            second = "Your last workout was \(sinceLast) days ago."
        } else if weekStreak > 1 {
            second = "\(weekStreak) weeks in a row with a workout."
        }
        return DashboardGreeting(kicker: kicker, title: title, lines: [goalLine] + (second.map { [$0] } ?? []))
    }
}
