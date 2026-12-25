import SwiftUI

/// Progress > Overview (design P07, P09): this week against the goal, workouts per week, where the
/// sets went in the last 30 days, and the latest record.
struct ProgressOverview: View {
    @Environment(Store.self) private var store
    let open: (ProgressRoute) -> Void

    var body: some View {
        if store.finished.isEmpty { empty } else { content }
    }

    private var content: some View {
        let weeks = store.weekSummaries(6)
        return VStack(alignment: .leading, spacing: 0) {
            thisWeek(weeks.last?.workouts ?? 0)
            SectionLabel(text: "Workouts per week").padding(.top, 20).padding(.bottom, 10)
            WeekBars(weeks: weeks, dates: true)
            bodyParts.padding(.top, 20)
            if let r = store.recentRecords(limit: 1).first {
                Button { open(.workout(r.workoutID)) } label: {
                    ProgressRow(title: "Recent record",
                                detail: "\(r.name) · \(Lift.text(r.entry, r.type, store.settings.unit))", chevron: true)
                }
                .buttonStyle(RowPressStyle())
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "This week").padding(.top, 20)
            WeekFigure(text: "0 of \(store.settings.weeklyGoal) workouts").padding(.top, 16)
            Text("Finish a workout to see weekly totals, muscle groups and records.")
                .font(.text(17, .regular))
                .lineSpacing(3)
                .foregroundStyle(Color.againMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            BigButton(title: "Go to Train", fill: .ink) { store.tab = .workout }.padding(.top, 14)
        }
    }

    private func thisWeek(_ workouts: Int) -> some View {
        let goal = max(1, store.settings.weeklyGoal)
        return VStack(alignment: .leading, spacing: 0) {
            PairStack {
                SectionLabel(text: "This week")
                Button { open(.week) } label: {
                    HStack(spacing: 5) {
                        Text("Details").font(.strong(17))
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.againAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
            }
            .padding(.top, 20)
            WeekFigure(text: "\(workouts) of \(goal) workouts").padding(.top, 16)
            Text("Weekly goal").font(.text(14)).foregroundStyle(Color.againMuted).padding(.top, 4)
            // Full at the goal; the number above goes on counting.
            GeometryReader { g in
                Capsule().fill(Color.againAccent)
                    .frame(width: g.size.width * min(1, CGFloat(workouts) / CGFloat(goal)))
            }
            .frame(height: 8)
            .padding(.vertical, 6)
            .accessibilityHidden(true)
        }
    }

    private var bodyParts: some View {
        let split = store.bodyPartSets(days: 30)
        let top = split.first?.sets ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "Sets by body part")
            Text("Last 30 days")
                .font(.text(14))
                .foregroundStyle(Color.againMuted)
                .padding(.top, 10)
                .padding(.bottom, 4)
            if split.isEmpty {
                Text("No sets in the last 30 days.").font(.text(17, .regular)).foregroundStyle(Color.againMuted)
            }
            ForEach(split, id: \.part) { row in
                let bar = GeometryReader { g in
                    Capsule().fill(Color.againAccent)
                        .frame(width: max(8, g.size.width * CGFloat(row.sets) / CGFloat(top)))
                }
                Group {
                    // The design keeps one line up to its large text; the accessibility sizes need two.
                    if ScreenFit.shared.factor > 1.4 {
                        VStack(spacing: 4) {
                            HStack {
                                Text(row.part.rawValue)
                                Spacer(minLength: 8)
                                Text("\(row.sets)").monospacedDigit()
                            }
                            bar.frame(height: 8)
                        }
                        .padding(.vertical, 6)
                    } else {
                        HStack(spacing: 12) {
                            Text(row.part.rawValue).frame(width: 93 * max(1, ScreenFit.shared.factor), alignment: .leading)
                            // As wide as drawn, less on a narrow phone.
                            bar.frame(maxWidth: 172).frame(height: 8).layoutPriority(1)
                            Spacer(minLength: 0)
                            Text("\(row.sets)").monospacedDigit().fixedSize()
                        }
                    }
                }
                .font(.text(17, .regular))
                .foregroundStyle(Color.againInk)
                .lineLimit(1)
                .frame(minHeight: 21)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.part.rawValue), \(row.sets == 1 ? "1 set" : "\(row.sets) sets")")
            }
        }
    }
}

/// "2 of 3 workouts": the page's one big number.
private struct WeekFigure: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.display(33, .bold).monospacedDigit())
            .tracking(-1.32)
            .foregroundStyle(Color.againInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 41)
    }
}

/// Workouts per week as bars, this week in apricot brown.
private struct WeekBars: View {
    let weeks: [WeekSummary]
    var dates = false

    var body: some View {
        // 20 pt a workout, as drawn, until a week has more than three.
        let unit = 60 / CGFloat(max(3, weeks.map(\.workouts).max() ?? 0))
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { i, w in
                VStack(spacing: 6) {
                    Text("\(w.workouts)").font(.text(17, .regular).monospacedDigit()).foregroundStyle(Color.againInk)
                    RoundedRectangle(cornerRadius: min(8, CGFloat(w.workouts) * unit / 2), style: .continuous)
                        .fill(i == weeks.count - 1 ? Color.againPeachBorder : Color.againAccent)
                        .frame(width: 26, height: CGFloat(w.workouts) * unit)
                    if dates {
                        Text(w.start.formatted(.dateTime.month(.defaultDigits).day()))
                            // Like a chart's axis, only so large: six dates share the width.
                            .font(Page.isNarrow ? .system(size: 14, weight: .medium).monospacedDigit() : .bounded(14, .medium).monospacedDigit())
                            .foregroundStyle(Color.againMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workouts per week, last \(weeks.count) weeks")
        .accessibilityValue(weeks.map { "\(Fmt.dayMonth($0.start)): \($0.workouts)" }.joined(separator: ", "))
    }
}

/// P10: this week in detail, last week, and how often the goal was met.
struct WeekDetail: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choosingGoal = false
    /// A new sheet each time, also while the last one is still closing.
    @State private var opened = 0

    var body: some View {
        let weeks = store.weekSummaries(8)
        let goal = store.settings.weeklyGoal
        let now = weeks[weeks.count - 1], last = weeks[weeks.count - 2]
        let past = weeks.dropLast()
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold))
                        Text("Overview").font(.strong(17))
                    }
                    .foregroundStyle(Color.againAccent)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .accessibilityLabel("Back to Overview")
                Spacer()
            }
            .padding(.horizontal, Page.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "This week").padding(.top, 12)
                    Text(days(now.start)).font(.text(14)).foregroundStyle(Color.againMuted).padding(.top, 20)
                    WeekFigure(text: workouts(now.workouts)).padding(.top, 16)
                    muted([sets(now.sets), volume(now.volumeKg)].compactMap { $0 }.joined(separator: " · ")).padding(.top, 8)
                    Button { opened += 1; choosingGoal = true } label: { SettingLabel(title: "Weekly goal", value: workouts(goal)) }
                        .buttonStyle(RowPressStyle())
                        .padding(.top, 13)
                    SectionLabel(text: "Last week").padding(.top, 20)
                    muted("\(workouts(last.workouts)) · \(sets(last.sets))").padding(.top, 10)
                    SectionLabel(text: "Past 8 weeks").padding(.top, 20).padding(.bottom, 10)
                    WeekBars(weeks: weeks)
                    // The week still running has not missed its goal yet.
                    muted("Goal met in \(past.filter { $0.workouts >= goal }.count) of \(past.count) completed weeks.").padding(.top, 14)
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $choosingGoal) { SettingsPanel(page: .goal).id(opened) }
    }

    private func workouts(_ n: Int) -> String { n == 1 ? "1 workout" : "\(n) workouts" }
    private func sets(_ n: Int) -> String { n == 1 ? "1 set" : "\(n) sets" }

    private func volume(_ kg: Double) -> String? {
        let unit = store.settings.unit
        return kg > 0 ? "\(Fmt.grouped(unit.fromKg(kg))) \(unit.rawValue)" : nil
    }

    /// "Dec 14 – 20", or "Dec 28 – Jan 3".
    private func days(_ start: Date) -> String {
        let cal = Calendar.mondayFirst
        let end = cal.date(byAdding: .day, value: 6, to: start) ?? start
        return "\(Fmt.dayMonth(start)) – \(cal.isDate(start, equalTo: end, toGranularity: .month) ? end.formatted(.dateTime.day()) : Fmt.dayMonth(end))"
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.text(17, .regular).monospacedDigit())
            .foregroundStyle(Color.againMuted)
            .fixedSize(horizontal: false, vertical: true)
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
    var workoutID: UUID
    var name: String
    var date: Date
    var entry: SetEntry
    var type: LogType
}

extension Store {
    /// One summary per Monday-start week, oldest first, ending with the current week.
    func weekSummaries(_ weeks: Int) -> [WeekSummary] {
        let stats = stats
        return stats.sum("weeks \(weeks)") {
            let cal = Calendar.mondayFirst
            let thisWeek = cal.startOfWeek(.now)
            var out = (0..<weeks).map { i in
                WeekSummary(start: cal.date(byAdding: .weekOfYear, value: i - weeks + 1, to: thisWeek) ?? thisWeek)
            }
            for w in stats.counted {
                guard let diff = cal.dateComponents([.weekOfYear], from: cal.startOfWeek(w.start), to: thisWeek).weekOfYear,
                      diff >= 0, diff < weeks else { continue }
                let i = weeks - 1 - diff
                out[i].workouts += 1
                out[i].sets += w.doneSetCount
                out[i].volumeKg += volumeKg(w)
            }
            return out
        }
    }

    /// Done sets per body part over the last `days` calendar days, today included, most first.
    func bodyPartSets(days: Int) -> [(part: BodyPart, sets: Int)] {
        let stats = stats
        return stats.sum("body parts \(days)") {
            let since = Calendar.current.date(byAdding: .day, value: 1 - days, to: Calendar.current.startOfDay(for: .now)) ?? .distantPast
            var counts: [BodyPart: Int] = [:]
            for w in stats.counted where w.start >= since {
                for e in w.exercises {
                    let n = e.sets.filter(\.done).count
                    if n > 0 { counts[info(e.name)?.bodyPart ?? .other, default: 0] += n }
                }
            }
            // Ties break by name so equal rows don't swap places between launches.
            return counts.map { (part: $0.key, sets: $0.value) }
                .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.part.rawValue < $1.part.rawValue }
        }
    }

    /// The newest record-setting sets, newest first.
    func recentRecords(limit: Int) -> [RecordRow] {
        let index = records
        var rows: [RecordRow] = []
        for id in index.newestFirst {
            for e in index.events(id) {
                rows.append(RecordRow(workoutID: id, name: e.name, date: e.date, entry: e.set, type: logType(e.name)))
            }
            if rows.count >= limit { break }
        }
        return Array(rows.prefix(limit))
    }
}
