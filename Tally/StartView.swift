import SwiftUI

/// Workout tab when nothing is in progress: the week, a one-tap "Start empty workout", the
/// templates (each with its own play button, a tap opens a preview), and an "Up next" dock
/// above the tab bar.
struct StartView: View {
    @Environment(Store.self) private var store
    @State private var editing: TemplateDraft?
    @State private var previewing: PreviewItem?
    /// Set by the preview's Edit/Save; the editor opens once the preview has gone.
    @State private var editAfterPreview: TemplateDraft?
    @State private var showSettings = false

    struct PreviewItem: Identifiable {
        var template: Template
        var isSaved: Bool
        var id: UUID { template.id }
    }

    var body: some View {
        let upNext = store.upNext()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.horizontal, 24)
                    ScreenTitle(text: "Workout")
                        .padding(.horizontal, 24)
                        .padding(.top, 2)

                    weekStrip
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                    weekSummary
                        .padding(.horizontal, 24)
                        .padding(.top, 12)

                    startEmptyButton(primary: upNext == nil)
                        .padding(.horizontal, 16)
                        .padding(.top, 20)

                    templatesHeader
                        .padding(.horizontal, 24)
                        .padding(.top, 24)
                        .padding(.bottom, 4)
                    templatesCard(hiding: upNext?.isSaved == true ? upNext?.template.id : nil)
                        .padding(.horizontal, 16)
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .dialBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let upNext {
                    dock(upNext)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .background {
                            LinearGradient(colors: [Dial.bgBottom.opacity(0), Dial.bgBottom],
                                           startPoint: .top, endPoint: .init(x: 0.5, y: 0.3))
                                .ignoresSafeArea()
                        }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $editing) { TemplateEditor(draft: $0) }
        .sheet(item: $previewing, onDismiss: {
            if let d = editAfterPreview { editAfterPreview = nil; editing = d }
        }) { item in
            TemplatePreview(template: item.template, isSaved: item.isSaved) {
                previewing = nil
                store.start(item.template)
            } onEdit: {
                if item.isSaved {
                    editAfterPreview = TemplateDraft(item.template)
                } else {
                    var d = TemplateDraft(nil)
                    d.template = Template(name: item.template.name, items: item.template.items)
                    d.id = d.template.id
                    editAfterPreview = d
                }
                previewing = nil
            }
        }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-settings") { showSettings = true }
            if args.contains("-templateEditor"), let t = store.templates.first { editing = TemplateDraft(t) }
            if args.contains("-demoPreview"), let u = store.upNext() {
                previewing = PreviewItem(template: u.template, isSaved: u.isSaved)
            }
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
        let cal = Calendar.mondayFirst
        guard let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var trainedDays: Set<Date> {
        let cal = Calendar.current
        return Set(store.finished.map { cal.startOfDay(for: $0.start) })
    }

    private var weekStrip: some View {
        let cal = Calendar.mondayFirst
        let trained = trainedDays
        return HStack(spacing: 0) {
            ForEach(weekDays, id: \.self) { day in
                let isToday = cal.isDateInToday(day)
                let didTrain = trained.contains(cal.startOfDay(for: day))
                VStack(spacing: 8) {
                    ZStack {
                        Capsule()
                            .fill(isToday ? Color.tallyAccent : didTrain ? Color.tallyInk : Color.tallyTickMinor)
                            .frame(width: 6, height: didTrain ? 30 : 12)
                            .shadow(color: isToday ? Color.tallyAccent.opacity(0.6) : .clear, radius: 6)
                    }
                    .frame(height: 30)
                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.text(12, isToday ? .semibold : .medium))
                        .foregroundStyle(isToday ? Color.tallyInk : Color.tallyMuted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide)))\(isToday ? ", today" : ""), \(didTrain ? "trained" : "rest")")
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 12)
        .padding(.horizontal, 8)
        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// "3 of 4 this week", against the Dashboard's weekly goal.
    private var weekSummary: some View {
        let goal = store.settings.weeklyGoal
        let done = store.thisWeekCount
        let note: String = switch done {
        case _ where done > goal: "Goal beaten"
        case goal: "Goal met"
        case goal - 1: "One more to hit your goal"
        default: "\(goal - done) more to hit your goal"
        }
        return HStack {
            (Text("\(done) of \(goal)").foregroundStyle(Color.tallyInk).font(.text(14, .semibold))
             + Text(" this week"))
                .monospacedDigit()
            Spacer()
            Text(note)
        }
        .font(.text(14))
        .foregroundStyle(Color.tallyMuted)
        .accessibilityElement(children: .combine)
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

    /// Templates, minus the one in the dock. Nothing when the dock holds the only one.
    @ViewBuilder
    private func templatesCard(hiding hidden: UUID?) -> some View {
        let last = store.lastDoneByName
        let shown = store.templates.filter { $0.id != hidden }
        if store.templates.isEmpty || !shown.isEmpty {
            card {
                if store.templates.isEmpty {
                    Button { editing = TemplateDraft(nil) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                            Text("New template: save a routine you repeat").font(.text(15))
                            Spacer()
                        }
                        .foregroundStyle(Color.tallyMuted)
                        .padding(.horizontal, 20)
                        .frame(height: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(shown) { t in
                    templateRow(t, lastDone: last[t.name.lowercased()])
                        .contextMenu {
                            Button(role: .destructive) { delete(t) } label: { Label("Delete", systemImage: "trash") }
                        }
                    if t.id != shown.last?.id { Hairline() }
                }
            }
        }
    }

    private func templateRow(_ t: Template, lastDone: Date?) -> some View {
        HStack(spacing: 12) {
            Button { previewing = PreviewItem(template: t, isSaved: true) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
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
                        Text(RelativeDay.text(lastDone))
                            .font(.text(13))
                            .foregroundStyle(Color.tallyMuted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the exercises, with Start and Edit.")

            Button { store.start(t) } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.tallyInk)
                    .frame(width: 40, height: 40)
                    .raised(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .disabled(t.items.isEmpty)
            .opacity(t.items.isEmpty ? 0.35 : 1)
            .accessibilityLabel("Start \(t.name)")
        }
        .padding(.leading, 20)
        .padding(.trailing, 10)
    }

    // MARK: Start empty

    /// One tap starts a workout with no exercises; the live screen opens on "Add your first
    /// exercise". Raised (secondary) while the Up next dock carries the cream Start, cream
    /// (primary) when there is no dock, so the screen never shows two primary buttons.
    private func startEmptyButton(primary: Bool) -> some View {
        Button { store.begin(name: Workout.defaultName(), items: []) } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                Text("Start empty workout").font(.display(19, .bold))
            }
            .foregroundStyle(primary ? Dial.ctaLabel : Color.tallyInk)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background {
                if primary { CTAFill() } else { MetalView(surface: .raised, shape: Capsule()) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityHint("Starts now. Add exercises as you go.")
    }

    // MARK: Up next dock

    private func dock(_ u: UpNext) -> some View {
        HStack(spacing: 12) {
            Button { previewing = PreviewItem(template: u.template, isSaved: u.isSaved) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("UP NEXT")
                        .font(.text(11, .semibold))
                        .tracking(0.9)
                        .foregroundStyle(Color.tallyMuted)
                    Text(u.template.name)
                        .font(.display(22, .bold))
                        .tracking(-0.4)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(dockLine(u))
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the exercises.")

            Button { store.start(u.template) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    Text("Start").font(.display(19, .bold))
                }
                .foregroundStyle(Dial.ctaLabel)
                .padding(.horizontal, 26)
                .frame(height: 56)
                .background { CTAFill() }
                .contentShape(Capsule())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Start \(u.template.name)")
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .raised(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func dockLine(_ u: UpNext) -> String {
        let n = u.template.items.count
        var s = n == 1 ? "1 exercise" : "\(n) exercises"
        if let d = u.lastDone { s += " · last done " + RelativeDay.text(d).lowercased() }
        return s
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func delete(_ t: Template) {
        withAnimation { store.templates.removeAll { $0.id == t.id } }
    }
}
