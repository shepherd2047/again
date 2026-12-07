import SwiftUI

/// History tab: a month calendar of trained days over the list of finished workouts.
struct HistoryView: View {
    @Environment(Store.self) private var store
    @State private var path: [UUID] = []
    @State private var month = Calendar.mondayFirst.dateInterval(of: .month, for: .now)?.start ?? .now

    var body: some View {
        NavigationStack(path: $path) {
            let all = store.historyNewestFirst
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 8) {
                        ScreenTitle(text: "History")
                        Spacer(minLength: 8)
                        if !all.isEmpty {
                            MonthNav(month: $month)
                                .padding(.trailing, -10)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.horizontal, 24)
                    Text(countLine(all.count))
                        .font(.text(14))
                        .monospacedDigit()
                        .foregroundStyle(Color.tallyMuted)
                        .padding(.top, 2)
                        .padding(.horizontal, 24)

                    if all.isEmpty {
                        emptyState
                    } else {
                        MonthCalendar(month: $month, workouts: all) { path.append($0) }
                            .padding(.top, 20)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                        list(all)
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .dialBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(workoutID: id, backTitle: "History")
            }
        }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-detail"), let w = all.first {
                path = [w.id]
            }
        }
        #endif
    }

    private var all: [Workout] { store.historyNewestFirst }

    private func countLine(_ n: Int) -> String {
        let total = n == 1 ? "1 workout" : "\(n) workouts"
        return "\(total) · \(store.thisWeekCount) this week"
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No workouts yet")
                .font(.display(19))
                .foregroundStyle(Color.tallyInk)
            Text("Finished workouts land here, with a calendar of the days you trained.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
                .fixedSize(horizontal: false, vertical: true)
            RaisedButton(title: "Go to Workout", height: 44) { store.tab = .workout }
                .padding(.top, 10)
        }
        .padding(.top, 32)
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private func list(_ all: [Workout]) -> some View {
        let cal = Calendar.mondayFirst
        let groups = Dictionary(grouping: all) { cal.dateInterval(of: .month, for: $0.start)!.start }
        let months = groups.keys.sorted(by: >)
        let current = cal.dateInterval(of: .month, for: .now)?.start
        ForEach(months, id: \.self) { m in
            let items = groups[m] ?? []
            SectionLabel(text: m == current ? "This month" : m.formatted(.dateTime.month(.wide).year()),
                         trailing: items.count == 1 ? "1 workout" : "\(items.count) workouts")
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 10)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, w in
                    if i > 0 { Hairline() }
                    Button { path.append(w.id) } label: { HistoryRow(workout: w) }
                        .buttonStyle(.plain)
                }
            }
            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
        }
    }
}

struct HistoryRow: View {
    @Environment(Store.self) private var store
    let workout: Workout

    var body: some View {
        let w = workout
        let prs = store.prCount(w)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(w.name)
                    .font(.display(17))
                    .tracking(-0.17)
                    .foregroundStyle(Color.tallyInk)
                    .lineLimit(1)
                Text(detailLine(w))
                    .font(.text(13))
                    .monospacedDigit()
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 4)
            if prs > 0 {
                HStack(spacing: 6) {
                    Circle().fill(Color.tallyAccent).frame(width: 5, height: 5)
                    Text(prs == 1 ? "1 PR" : "\(prs) PRs")
                        .font(.text(13, .semibold))
                        .foregroundStyle(Color.tallyInk)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.tallyMuted)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 68)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detailLine(_ w: Workout) -> String {
        let unit = store.settings.unit
        let cal = Calendar.mondayFirst
        let day = cal.isDateInToday(w.start) ? "Today"
            : cal.isDateInYesterday(w.start) ? "Yesterday"
            : w.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let mins = Fmt.duration((w.end ?? w.start).timeIntervalSince(w.start))
        var parts = [day, mins]
        if store.volumeKg(w) > 0 { parts.append("\(Fmt.grouped(unit.fromKg(store.volumeKg(w)))) \(unit.rawValue)") }
        parts.append(w.doneSetCount == 1 ? "1 set" : "\(w.doneSetCount) sets")
        return parts.joined(separator: " · ")
    }
}

/// Month name with previous/next chevrons, shown beside the title.
struct MonthNav: View {
    @Binding var month: Date
    private let cal = Calendar.mondayFirst

    var body: some View {
        let thisMonth = cal.dateInterval(of: .month, for: .now)!.start
        HStack(spacing: 0) {
            Text(month.formatted(cal.component(.year, from: month) == cal.component(.year, from: .now)
                                 ? .dateTime.month(.wide) : .dateTime.month(.abbreviated).year()))
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .padding(.trailing, 4)
            arrow("chevron.left", label: "Previous month", enabled: true) { shift(-1) }
            arrow("chevron.right", label: "Next month", enabled: month < thisMonth) { shift(1) }
        }
    }

    private func arrow(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Color.tallyInk : Color.tallyTickMinor)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func shift(_ by: Int) {
        if let m = cal.date(byAdding: .month, value: by, to: month) {
            withAnimation(.snappy(duration: 0.2)) { month = m }
        }
    }
}

/// Compact Monday-first month grid in a well. Trained days are knobs; today has an accent ring.
struct MonthCalendar: View {
    @Binding var month: Date
    let workouts: [Workout]
    let open: (UUID) -> Void

    private let cal = Calendar.mondayFirst
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let byDay = Dictionary(grouping: workouts) { cal.startOfDay(for: $0.start) }
        let thisMonth = cal.dateInterval(of: .month, for: .now)!.start
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(weekdayLetters.enumerated()), id: \.offset) { _, l in
                Text(l.uppercased())
                    .font(.text(11, .semibold))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(height: 22)
            }
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(day, trained: byDay[day])
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -40, month < thisMonth { shift(1) }
            if v.translation.width > 40 { shift(-1) }
        })
    }

    private var weekdayLetters: [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols  // Sunday first
        return Array(s[1...] + s[..<1])
    }

    /// Leading blanks, then each day of the month.
    private var cells: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)  // 1 = Sunday
        let lead = (weekday + 5) % 7
        let days = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: lead) + days
    }

    @ViewBuilder
    private func dayCell(_ day: Date, trained: [Workout]?) -> some View {
        let isToday = cal.isDateInToday(day)
        let n = Text(day.formatted(.dateTime.day()))
            .font(.text(14, trained == nil ? .medium : .semibold).monospacedDigit())
        let circle = ZStack {
            if trained != nil {
                Color.clear.frame(width: 36, height: 36).knob(Circle())
                n.foregroundStyle(Color.tallyOnKnob)
            } else {
                n.foregroundStyle(day > .now ? Color.tallyMuted.opacity(0.45) : Color.tallyMuted)
            }
            if isToday {
                Circle().strokeBorder(Color.tallyAccent, lineWidth: 1.5).frame(width: 36, height: 36)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .contentShape(Rectangle())

        if let w = trained?.max(by: { $0.start < $1.start }) {
            Button { open(w.id) } label: { circle }
                .buttonStyle(.plain)
                .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(w.name)")
        } else {
            circle.accessibilityHidden(true)
        }
    }

    private func shift(_ by: Int) {
        if let m = cal.date(byAdding: .month, value: by, to: month) {
            withAnimation(.snappy(duration: 0.2)) { month = m }
        }
    }
}
