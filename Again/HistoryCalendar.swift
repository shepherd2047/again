import SwiftUI

extension Calendar {
    /// The history calendar starts its weeks on Sunday; weekly goals still count from Monday.
    /// Made anew each time: a kept copy would stay in the time zone the app was started in.
    static var sundayFirst: Calendar {
        var c = Calendar.current
        c.firstWeekday = 1
        c.minimumDaysInFirstWeek = 1
        return c
    }
}

extension Date {
    var startOfMonth: Date { Calendar.current.dateInterval(of: .month, for: self)?.start ?? self }

    /// The start of the same calendar day in another time zone.
    func sameDay(from old: TimeZone, to new: TimeZone) -> Date {
        var a = Calendar.current, b = Calendar.current
        a.timeZone = old
        b.timeZone = new
        return b.date(from: a.dateComponents([.era, .year, .month, .day], from: self)).map(b.startOfDay) ?? self
    }
}

/// "‹  December 2026  ›". The title opens the months.
struct MonthNav: View {
    let title: String
    /// What an arrow moves by: "month", or "week" on a narrow phone.
    let unit: String
    let canGoOn: Bool
    let shift: (Int) -> Void
    let pick: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ArrowButton(symbol: "chevron.left", label: "Previous \(unit)", edge: .leading) { shift(-1) }
            Spacer(minLength: 0)
            Button(action: pick) {
                Text(title).font(.bounded(17)).foregroundStyle(Color.againAccent).lineLimit(1)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .accessibilityHint("Choose a month")
            Spacer(minLength: 0)
            ArrowButton(symbol: "chevron.right", label: "Next \(unit)", edge: .trailing, enabled: canGoOn) { shift(1) }
        }
        .frame(height: 48)
    }
}

private struct ArrowButton: View {
    let symbol: String
    let label: String
    let edge: Alignment
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(enabled ? Color.againAccent : Color.againDisabled)
                .frame(width: 44, height: 44, alignment: edge)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// The days of a month, or of one week. One dot under a day with a workout, two for more.
struct MonthCalendar: View {
    let month: Date
    /// First day of the only week shown, or nil for the whole month.
    let week: Date?
    /// Seven 44 pt days don't fit: the month scrolls sideways rather than shrink them.
    let scrolls: Bool
    @Binding var day: Date?
    let counts: [Date: Int]
    let shift: (Int) -> Void

    private let cal = Calendar.sundayFirst

    var body: some View {
        if scrolls {
            ScrollView(.horizontal) { grid.frame(width: 7 * 46) }.scrollIndicators(.hidden)
        } else {
            grid
                // Seven 44 pt days on a 320 pt screen need part of its margins.
                .padding(.horizontal, week == nil ? 0 : -10)
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                    guard abs(v.translation.width) > max(40, abs(v.translation.height)) else { return }
                    shift(v.translation.width < 0 ? 1 : -1)
                })
        }
    }

    private var grid: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(Array(cal.veryShortStandaloneWeekdaySymbols.enumerated()), id: \.offset) { _, l in
                    Text(l).font(.bounded(14, .medium)).foregroundStyle(Color.againMuted).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(row, id: \.self) { d in
                            if week != nil || cal.isDate(d, equalTo: month, toGranularity: .month) {
                                cell(d)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 44)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Whole weeks: as many as the month needs, four to six.
    private var rows: [[Date]] {
        let first = week ?? cal.startOfWeek(month)
        let last = cal.dateInterval(of: .month, for: month)?.end ?? month
        var out: [[Date]] = []
        var start = first
        repeat {
            out.append((0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) })
            guard let next = cal.date(byAdding: .day, value: 7, to: start) else { break }
            start = next
        } while week == nil && start < last
        return out
    }

    private func cell(_ d: Date) -> some View {
        let on = day.map { cal.isDate(d, inSameDayAs: $0) } ?? false
        let count = counts[cal.startOfDay(for: d)] ?? 0
        let future = d > .now
        return Button { day = on ? nil : cal.startOfDay(for: d) } label: {
            Text(d.formatted(.dateTime.day()))
                .font(.bounded(17).monospacedDigit())
                .foregroundStyle(on ? Color.againOnAccent : future ? Color.againDisabled : Color.againInk)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 2) {
                        ForEach(0..<min(count, 2), id: \.self) { _ in
                            Circle().fill(on ? Color.againOnAccent : Color.againPeachBorder).frame(width: 3.5, height: 3.5)
                        }
                    }
                    .padding(.bottom, 5)
                }
                .background { if on { Capsule().fill(Color.againFillMark) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel("\(d.formatted(date: .complete, time: .omitted)), \(count == 0 ? "no workouts" : count == 1 ? "1 workout" : "\(count) workouts")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The twelve months of a year, and today (H16).
struct MonthSheet: View {
    @Environment(\.dismiss) private var dismiss
    let month: Date
    /// The month to show, and whether today should be selected in it.
    let pick: (Date, Bool) -> Void
    @State private var year: Date

    private let cal = Calendar.current

    init(month: Date, pick: @escaping (Date, Bool) -> Void) {
        self.month = month
        self.pick = pick
        _year = State(initialValue: Calendar.current.dateInterval(of: .year, for: month)?.start ?? month)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ArrowButton(symbol: "chevron.left", label: "Previous year", edge: .leading) { shift(-1) }
                Spacer(minLength: 0)
                Text(year.formatted(.dateTime.year())).font(.display(17, .bold).monospacedDigit()).foregroundStyle(Color.againInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                ArrowButton(symbol: "chevron.right", label: "Next year", edge: .trailing,
                            enabled: !cal.isDate(year, equalTo: .now, toGranularity: .year)) { shift(1) }
            }
            .padding(.top, -4)
            VStack(spacing: 14) {
                ForEach(0..<4, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { c in
                            if let m = cal.date(byAdding: .month, value: r * 3 + c, to: year) { button(m) }
                        }
                    }
                    .background(Color.againSoft, in: Capsule())
                }
            }
            .padding(.top, 10)
            BigButton(title: "Today", fill: .ink) { pick(Date.now.startOfMonth, true); dismiss() }.padding(.top, 14)
        }
        .fittedSheet()
    }

    private func button(_ m: Date) -> some View {
        let on = cal.isDate(m, equalTo: month, toGranularity: .month)
        let future = m > .now
        return Button { pick(m, false); dismiss() } label: {
            Text(m.formatted(.dateTime.month(.abbreviated)))
                .font(.bounded(15))
                .foregroundStyle(on ? Color.againOnAccent : future ? Color.againDisabled : Color.againMuted)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background { if on { Capsule().fill(Color.againFillMark) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(m.formatted(.dateTime.month(.wide).year()))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shift(_ by: Int) { year = cal.date(byAdding: .year, value: by, to: year) ?? year }
}
