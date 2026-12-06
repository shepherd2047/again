import SwiftUI

/// Workout tab when nothing is in progress: start empty, from a template, or repeat a recent workout.
struct StartView: View {
    @Environment(Store.self) private var store
    @State private var editing: TemplateDraft?
    @State private var showSettings = false
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.horizontal, 24)
                    ScreenTitle(text: "Workout")
                        .padding(.horizontal, 24)
                        .padding(.top, 2)

                    weekStrip
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                    weekSummary
                        .padding(.horizontal, 24)
                        .padding(.top, 14)

                    templatesHeader
                        .padding(.horizontal, 24)
                        .padding(.top, 30)
                        .padding(.bottom, 6)
                    templatesCard
                        .padding(.horizontal, 16)

                    let recent = Array(store.historyNewestFirst.prefix(3))
                    if !recent.isEmpty {
                        SectionLabel(text: "Recent")
                            .padding(.horizontal, 24)
                            .padding(.top, 30)
                            .padding(.bottom, 10)
                        card {
                            ForEach(Array(recent.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Hairline() }
                                recentRow(w)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .dialBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BigButton(title: "Start empty workout") { store.startEmpty() }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                    .background {
                        LinearGradient(colors: [Dial.bgBottom.opacity(0), Dial.bgBottom],
                                       startPoint: .top, endPoint: .init(x: 0.5, y: 0.35))
                            .ignoresSafeArea()
                    }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(workoutID: id, backTitle: "Workout")
            }
        }
        .sheet(item: $editing) { TemplateEditor(draft: $0) }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-settings") { showSettings = true }
            if args.contains("-templateEditor"), let t = store.templates.first { editing = TemplateDraft(t) }
        }
        #endif
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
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
        .padding(.top, 4)
    }

    // MARK: Week strip

    private var weekDays: [Date] {
        let cal = Calendar.current
        guard let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var trainedDays: Set<Date> {
        let cal = Calendar.current
        return Set(store.finished.map { cal.startOfDay(for: $0.start) })
    }

    private var weekStrip: some View {
        let cal = Calendar.current
        let trained = trainedDays
        return HStack(spacing: 0) {
            ForEach(weekDays, id: \.self) { day in
                let isToday = cal.isDateInToday(day)
                let didTrain = trained.contains(cal.startOfDay(for: day))
                VStack(spacing: 10) {
                    ZStack {
                        Capsule()
                            .fill(isToday ? Color.tallyAccent : didTrain ? Color.tallyInk : Color.tallyTickMinor)
                            .frame(width: 6, height: didTrain || isToday ? 34 : 12)
                            .shadow(color: isToday ? Color.tallyAccent.opacity(0.6) : .clear, radius: 6)
                    }
                    .frame(height: 34)
                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.text(12, isToday ? .semibold : .medium))
                        .foregroundStyle(isToday ? Color.tallyInk : Color.tallyMuted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide)))\(isToday ? ", today" : ""), \(didTrain ? "trained" : "rest")")
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 8)
        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var weekSummary: some View {
        let cal = Calendar.current
        let days = weekDays
        let count = store.finished.filter { w in days.contains { cal.isDate($0, inSameDayAs: w.start) } }.count
        let trainedToday = store.finished.contains { cal.isDateInToday($0.start) }
        return HStack {
            (Text(count == 1 ? "1 workout" : "\(count) workouts").foregroundStyle(Color.tallyInk).font(.text(14, .semibold))
             + Text(" this week"))
                .monospacedDigit()
            Spacer()
            Text(trainedToday ? "Today is a training day" : "Nothing logged today")
        }
        .font(.text(14))
        .foregroundStyle(Color.tallyMuted)
    }

    // MARK: Templates

    private var templatesHeader: some View {
        HStack {
            SectionLabel(text: "Templates")
            Button { editing = TemplateDraft(nil) } label: {
                Text("New")
                    .font(.text(14))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New template")
        }
    }

    @ViewBuilder private var templatesCard: some View {
        if store.templates.isEmpty {
            card {
                Button { editing = TemplateDraft(nil) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                        Text("New template: save a routine you repeat").font(.text(15))
                        Spacer()
                    }
                    .foregroundStyle(Color.tallyMuted)
                    .padding(.horizontal, 20)
                    .frame(height: 72)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else {
            let last = lastDoneByName
            card {
                ForEach(Array(store.templates.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { Hairline() }
                    templateRow(t, lastDone: last[t.name.lowercased()])
                        .contextMenu {
                            Button { store.start(t) } label: { Label("Start", systemImage: "play") }
                            Button { editing = TemplateDraft(t) } label: { Label("Edit", systemImage: "pencil") }
                            Button(role: .destructive) { delete(t) } label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }
        }
    }

    /// Most recent finished workout per (lowercased) name.
    private var lastDoneByName: [String: Date] {
        var d: [String: Date] = [:]
        for w in store.finished {
            let k = w.name.lowercased()
            if d[k].map({ w.start > $0 }) ?? true { d[k] = w.start }
        }
        return d
    }

    private func templateRow(_ t: Template, lastDone: Date?) -> some View {
        Button { store.start(t) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.name)
                        .font(.display(18))
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                    Text(t.items.isEmpty ? "No exercises yet" : t.items.map(\.exerciseName).joined(separator: ", "))
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let lastDone {
                    Text(relativeDay(lastDone))
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.tallyMuted)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Starts a workout from this template. Touch and hold to edit or delete.")
    }

    private func relativeDay(_ d: Date) -> String {
        let cal = Calendar.current
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day ?? 0
        switch n {
        case ..<1: return "Today"
        case 1: return "Yesterday"
        default: return "\(n) days ago"
        }
    }

    // MARK: Recent

    private func recentRow(_ w: Workout) -> some View {
        HStack(spacing: 12) {
            Button { path.append(w.id) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(w.name)
                        .font(.display(18))
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                    Text(recentLine(w))
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            RaisedButton(title: "Repeat") { store.repeatWorkout(w) }
                .accessibilityLabel("Repeat \(w.name)")
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 68)
    }

    private func recentLine(_ w: Workout) -> String {
        let day = w.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let mins = Fmt.duration((w.end ?? w.start).timeIntervalSince(w.start))
        return "\(day) · \(mins) · \(w.doneSetCount) sets"
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func delete(_ t: Template) {
        withAnimation { store.templates.removeAll { $0.id == t.id } }
    }
}
