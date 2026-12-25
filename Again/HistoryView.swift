import SwiftUI

/// History tab (design H01-H05, H16, F10, F12): the month over every finished workout, newest first.
/// Picking a day lists only that day until "Show all workouts".
struct HistoryView: View {
    @Environment(Store.self) private var store
    @State private var path: [UUID] = []
    @State private var month = Date.now.startOfMonth
    @State private var day: Date?
    @State private var days = HistoryDays()
    @State private var pickingMonth = false
    @State private var showsDamaged = false
    /// "Upper Body deleted", for two seconds.
    @State private var deleted: String?
    /// Too narrow for seven 44 pt days: the week is shown until a month is asked for.
    @State private var isNarrow = false
    @State private var wholeMonth = false
    @State private var week = Calendar.sundayFirst.startOfWeek(.now)

    /// Room there is now, and the height the list keeps: the last room without a workout over it.
    @State private var room: CGFloat?
    @State private var listHeight: CGFloat?
    /// A workout is open, or has just closed and the bars are not back yet.
    @State private var covered = false
    /// The time zone `month`, `day` and `week` were set in.
    @State private var zone = TimeZone.current

    private var showsWeek: Bool { isNarrow && !wholeMonth }

    var body: some View {
        let _ = days.update(store)
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if !days.days.isEmpty {
                    MonthNav(title: showsWeek ? weekTitle : month.formatted(.dateTime.month(.wide).year()),
                             unit: showsWeek ? "week" : "month",
                             canGoOn: showsWeek ? week < Calendar.sundayFirst.startOfWeek(.now) : month < Date.now.startOfMonth,
                             shift: shift) { pickingMonth = true }
                        .padding(.horizontal, 22)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ScreenTitle(text: "History").padding(.top, 12)
                        if store.damaged.count > 0 {
                            SheetRow(title: store.damaged.title, leads: true, inset: 10) { showsDamaged = true }
                                .padding(.top, 12)
                        }
                        if days.days.isEmpty {
                            emptyState
                        } else {
                            MonthCalendar(month: month, week: showsWeek ? week : nil, scrolls: isNarrow && wholeMonth, day: $day,
                                          counts: days.byDay.mapValues(\.count), shift: shift)
                                .padding(.top, 24)
                            if let day { dayList(day) } else { fullList }
                        }
                    }
                    .padding(.horizontal, isNarrow ? 16 : 22)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .scrollsToTop()
            }
            // The bars under the list go away while a workout is open. A taller list would slide down when it is
            // at its end, and stay there on the way back (F10), so it keeps the height it had.
            .frame(maxHeight: listHeight ?? .infinity)
            .frame(maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0; if !covered { listHeight = $0 } }
            .overlay(alignment: .bottom) { deletedBar }
            .dialBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(workoutID: id, backTitle: "History") { name in
                    withAnimation(.easeOut(duration: 0.2)) { deleted = name }
                }
            }
        }
        #if DEBUG
        // The width of the smallest zoomed phone.
        .frame(maxWidth: ProcessInfo.processInfo.arguments.contains("-demoNarrow") ? 320 : .infinity)
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
            // The same days stay on screen, now starting at the new midnight.
            let new = TimeZone.current
            month = month.sameDay(from: zone, to: new)
            week = week.sameDay(from: zone, to: new)
            day = day?.sameDay(from: zone, to: new)
            zone = new
        }
        .onChange(of: path.isEmpty) { _, empty in
            store.historyPageOpen = !empty
            guard empty else { covered = true; return }
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                guard path.isEmpty else { return }
                covered = false
                listHeight = room
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width <= 350 } action: { isNarrow = $0 }
        .sheet(isPresented: $showsDamaged) { DamagedSheet() }
        .sheet(isPresented: $pickingMonth) {
            MonthSheet(month: month) { m, today in
                month = m
                wholeMonth = true
                if today { day = Calendar.current.startOfDay(for: .now) }
            }
        }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-demoHistory") { store.addDemoHistory() }
            if args.contains("-detail"), let w = store.historyNewestFirst.first { path = [w.id] }
            if args.contains("-demoDay"), let w = store.historyNewestFirst.first {
                day = Calendar.current.startOfDay(for: w.start)
                month = w.start.startOfMonth
            }
        }
        #endif
    }

    private var weekTitle: String {
        let end = Calendar.sundayFirst.date(byAdding: .day, value: 6, to: week) ?? week
        let f = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(week.formatted(f)) – \(end.formatted(f))"
    }

    private func shift(_ by: Int) {
        let cal = Calendar.sundayFirst
        withAnimation(.easeOut(duration: 0.2)) {
            if showsWeek {
                week = min(cal.date(byAdding: .weekOfYear, value: by, to: week) ?? week, cal.startOfWeek(.now))
                month = week.startOfMonth
            } else {
                month = min(cal.date(byAdding: .month, value: by, to: month) ?? month, Date.now.startOfMonth)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("FigureWalk")
                .resizable()
                .scaledToFit()
                .frame(width: 180, height: 178)
                .frame(maxWidth: .infinity)
                .background(Color.againFigurePanel, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .accessibilityHidden(true)
            title("Your first workout").padding(.top, 20).padding(.bottom, 10)
            note("Finish a workout to see your sets and dates here.")
            BigButton(title: "Go to Train", fill: .ink) { store.tab = .workout }.padding(.top, 14)
        }
        .padding(.top, 20)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.display(21, .bold))
            .tracking(-0.52)
            .foregroundStyle(Color.againInk)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.text(17, .regular)).lineSpacing(3).foregroundStyle(Color.againMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func dayList(_ day: Date) -> some View {
        let items = days.byDay[day] ?? []
        PairStack(alignment: .firstTextBaseline) {
            title(day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            if !ScreenFit.isLarge { Spacer(minLength: 8) }
            SheetTextButton(title: "Show all workouts") { self.day = nil }
        }
        .padding(.top, 16)
        if items.isEmpty { note("No workouts on this day.").padding(.top, 2) }
        rows(items)
    }

    private var fullList: some View {
        ForEach(days.days) { d in
            title(dayTitle(d.id)).padding(.top, 20).padding(.bottom, 10)
            rows(d.workouts)
        }
    }

    /// "December 15", with the year once it is another one.
    private func dayTitle(_ d: Date) -> String {
        let f = Date.FormatStyle.dateTime.month(.wide).day()
        return d.formatted(Calendar.current.isDate(d, equalTo: .now, toGranularity: .year) ? f : f.year())
    }

    private func rows(_ items: [Workout]) -> some View {
        ForEach(items) { w in
            Button { path.append(w.id) } label: { HistoryRow(workout: w) }
                .buttonStyle(RowPressStyle())
        }
    }

    @ViewBuilder private var deletedBar: some View {
        if let deleted {
            Text("\(deleted) deleted")
                .font(.text(17, .regular))
                .foregroundStyle(Color.againInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.againSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 22)
                .padding(.bottom, 6)
                .transition(.opacity)
                .task {
                    AccessibilityNotification.Announcement("\(deleted) deleted").post()
                    try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 10 : 2))
                    if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { self.deleted = nil } }
                }
        }
    }
}

/// "Evening rows / 36 min · 20 sets          6:15 PM ›"
struct HistoryRow: View {
    let workout: Workout

    var body: some View {
        let w = workout
        PairStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(w.name.isEmpty ? "Workout" : w.name)
                    .font(.strong(17)).foregroundStyle(Color.againInk).multilineTextAlignment(.leading)
                Text([w.length.map(Fmt.duration), TemplateItemRow.sets(w.doneSetCount)].compactMap { $0 }.joined(separator: " · "))
                    .font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted)
            }
            if !ScreenFit.isLarge { Spacer(minLength: 0) }
            HStack(spacing: 5) {
                Text(w.start.formatted(date: .omitted, time: .shortened)).font(.text(16).monospacedDigit())
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Color.againAccent)
            .fixedSize()
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 69, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
