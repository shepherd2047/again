import SwiftUI

/// Progress tab (design P01-P12, G01-G12): one exercise over time, or the overview of all training.
/// The exercise, metric, period and chosen session live here, so opening a workout and coming back
/// finds the page as it was.
struct ProgressTab: View {
    @Environment(Store.self) private var store
    @State private var page: Page = .exercises
    @State private var path: [ProgressRoute] = []
    /// Nil: the first exercise of the newest workout.
    @State private var chosen: String?
    /// Nil: the exercise's default.
    @State private var metric: ProgressMetric?
    @State private var range: ProgressRange = .month
    /// The chosen session, kept while another metric or period can't show it. Nil: the newest.
    @State private var picked: UUID?
    @State private var choosingMetric = false
    @State private var choosingExercise = false

    enum Page: Hashable { case exercises, overview }

    var body: some View {
        // A name that is no longer in history (its workout was deleted) gives way to the default.
        let name = chosen.flatMap { store.sessions($0).isEmpty ? nil : $0 } ?? store.latestExercise
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Progress").padding(.top, 12)
                    CapsuleSegments(options: [(Page.exercises, "Exercises"), (.overview, "Overview")], selection: $page)
                        .padding(.top, 20)
                    switch page {
                    case .exercises: if let name { exercise(name) } else { noExercises }
                    case .overview: ProgressOverview { path.append($0) }
                    }
                }
                .padding(.horizontal, Again.Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollsToTop {
                defer { path = [] }
                return !path.isEmpty
            }
            .dialBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProgressRoute.self) { route in
                switch route {
                case .workout(let id): WorkoutDetailView(workoutID: id, backTitle: "Progress")
                case .week: WeekDetail()
                }
            }
        }
        // The same exercise under its new name stays on the page.
        .onChange(of: store.renamed) { _, renamed in
            if let renamed, let c = chosen, c.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == renamed.from { chosen = renamed.to }
        }
        .fullScreenCover(isPresented: $choosingExercise) {
            ProgressExercisePicker(current: name.map(store.exerciseKey)) { choose($0) }
        }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-exercise"), i + 1 < args.count { chosen = args[i + 1] }
            if args.contains("-overview") { page = .overview }
        }
        #endif
    }

    private func choose(_ name: String) {
        chosen = name
        metric = nil
        picked = nil
    }

    // MARK: One exercise

    @ViewBuilder
    private func exercise(_ name: String) -> some View {
        let all = store.sessions(name)
        let options = ProgressMetric.options(store.logType(name), all)
        let metric = self.metric.flatMap { options.contains($0) ? $0 : nil } ?? options[0]
        let trend = ProgressTrend(all, metric: metric, range: range, unit: store.settings.unit,
                                  picked: picked, lastTime: store.settings.lastTime)
        header(name, metric: metric, options: options).padding(.top, 9)
        Hairline()
        CapsuleSegments(options: ProgressRange.allCases.map { ($0, $0.rawValue) }, selection: $range)
            .padding(.top, 9)
        if trend.rows.isEmpty {
            SectionLabel(text: "No sessions in this range").padding(.top, 20)
            BigButton(title: "Show all time", fill: .ink) { withAnimation { range = .all } }.padding(.top, 10)
        } else {
            if let s = trend.selected {
                summary(trend, s).padding(.top, 16)
                TrendChart(title: "\(name), \(metric.title)", trend: trend) { id in
                    chosen = name
                    picked = id
                }
                .padding(.vertical, 12)
                openRow("View workout", "\(s.label) · \(trend.valueText(s) ?? "")", chevron: true) { open(s, name) }
            } else {
                nothingToMeasure(trend).padding(.top, 20)
            }
            SectionLabel(text: "Recent sessions").padding(.top, 20).padding(.bottom, 10)
            ForEach(trend.rows.suffix(8).reversed()) { r in
                openRow(r.label, trend.detail(r), value: trend.valueText(r) ?? "—") { open(r, name) }
                    .accessibilityLabel("\(r.fullLabel), \(trend.detail(r)), \(trend.valueText(r) ?? "no \(metric.missing)")")
            }
        }
    }

    private func open(_ r: ProgressTrend.Row, _ name: String) {
        // Hold on to this exercise even if the visit changes which workout is the newest.
        chosen = name
        path.append(.workout(r.id))
    }

    private func header(_ name: String, metric: ProgressMetric, options: [ProgressMetric]) -> some View {
        PairStack {
            Button { choosingExercise = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(name).font(.strong(17)).foregroundStyle(Color.againInk).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.againInk)
                    }
                    Text(metric.title).font(.text(14)).foregroundStyle(Color.againMuted)
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .accessibilityLabel("Exercise, \(name), \(metric.title)")
            .accessibilityHint("Choose another exercise")
            if options.count > 1 {
                Button { choosingMetric = true } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("Metric").font(.strong(17))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Color.againAccent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .accessibilityLabel("Metric, \(metric.title)")
                .sheet(isPresented: $choosingMetric) {
                    MetricSheet(name: name, options: options, current: metric) { m in
                        chosen = name
                        self.metric = m
                    }
                }
            }
        }
        .padding(.vertical, 7)
    }

    /// The number, what it came from, and only a gain that compares like with like.
    private func summary(_ t: ProgressTrend, _ s: ProgressTrend.Row) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FlowRow(spacing: 6) {
                Text(t.valueText(s) ?? "")
                    .foregroundStyle(Color.againInk)
                if let gain = t.gain {
                    Text(gain)
                        .font(.display(28, .bold).monospacedDigit())
                        .foregroundStyle(Color.againOnPeach)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 39)
                        .background(Color.againPeach, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityLabel("\(gain) from the session before")
                }
            }
            .font(.display(33, .bold).monospacedDigit())
            .tracking(-1.32)
            .frame(minHeight: 41)
            Text(t.caption(s)).font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted)
            if let less = t.lessAssistance {
                Text(less).font(.text(17, .regular)).foregroundStyle(Color.againMuted)
            }
            if let note = t.note {
                Text(note).font(.text(14)).foregroundStyle(Color.againMuted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Sessions in the period, but none with this metric (G12): the list stays, no point is made up.
    @ViewBuilder
    private func nothingToMeasure(_ t: ProgressTrend) -> some View {
        let heavy = t.rows.contains { ProgressMetric.heaviest.best(in: $0.session) != nil }
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: t.metric == .e1RM ? "No estimate yet" : "No \(t.metric.missing) logged")
            Text(t.metric != .e1RM ? "The sessions in this range have no \(t.metric.missing) to compare."
                 : heavy ? "This range only has sets above 10 reps. To see an estimate, log 1–10 reps with a weight."
                 : "This range has no sets with a weight. To see an estimate, log 1–10 reps with a weight.")
                .font(.text(17, .regular))
                .lineSpacing(3)
                .foregroundStyle(Color.againMuted)
                .fixedSize(horizontal: false, vertical: true)
            if t.metric == .e1RM, heavy {
                BigButton(title: "Show heaviest weight", fill: .ink) { metric = .heaviest }.padding(.top, 4)
            } else if range != .all {
                BigButton(title: "Show all time", fill: .ink) { withAnimation { range = .all } }.padding(.top, 4)
            }
        }
    }

    private func openRow(_ title: String, _ detail: String, value: String? = nil, chevron: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) { ProgressRow(title: title, detail: detail, value: value, chevron: chevron) }
            .buttonStyle(RowPressStyle())
    }

    private var noExercises: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Start a trend")
            Text("Log an exercise to see its first point here. Repeat it to compare sessions.")
                .font(.text(17, .regular))
                .lineSpacing(3)
                .foregroundStyle(Color.againMuted)
                .fixedSize(horizontal: false, vertical: true)
            BigButton(title: "Go to Train", fill: .ink) { store.tab = .workout }.padding(.top, 4)
        }
        .padding(.top, 20)
    }
}

/// Pages pushed on the Progress tab.
enum ProgressRoute: Hashable { case workout(UUID), week }

/// A 69 pt row: title over a detail, and a value or a chevron at the end.
struct ProgressRow: View {
    let title: String
    let detail: String
    var value: String?
    var chevron = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.strong(17)).foregroundStyle(Color.againInk).multilineTextAlignment(.leading)
                Text(detail).font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if let value { Text(value).font(.text(16).monospacedDigit()).foregroundStyle(Color.againAccent) }
            if chevron {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.againAccent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 69)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}

/// P05: what to measure the exercise by.
private struct MetricSheet: View {
    @Environment(\.dismiss) private var dismiss
    let name: String
    let options: [ProgressMetric]
    let current: ProgressMetric
    let choose: (ProgressMetric) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeading(title: name)
            ForEach(options) { m in
                SheetRow(title: m.title, checked: m == current) {
                    choose(m)
                    dismiss()
                }
            }
            BigButton(title: "Cancel", fill: .ink) { dismiss() }.padding(.top, 10)
        }
        .fittedSheet()
    }
}

/// P06: only exercises with something logged. Nothing is created here.
private struct ProgressExercisePicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// `ExerciseKey` of the one on the page.
    let current: String?
    let choose: (String) -> Void
    @State private var query = ""
    @FocusState private var typing: Bool

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = store.trainedExercises.filter { matches($0, q) }
        VStack(spacing: 0) {
            ZStack {
                Text("Exercises").font(.display(17, .bold)).foregroundStyle(Color.againInk).accessibilityAddTraits(.isHeader)
                HStack {
                    SheetTextButton(title: "Cancel") { dismiss() }
                    Spacer()
                }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, Again.Page.margin)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    NameField(label: "Search exercises", prompt: "Name or equipment", text: $query, focus: $typing)
                        .autocorrectionDisabled()
                        .padding(.top, 6)
                    SectionLabel(text: "Recorded exercises").padding(.top, 20).padding(.bottom, 10)
                    ForEach(found) { e in
                        Button {
                            choose(e.name)
                            dismiss()
                        } label: { row(e) }
                        .buttonStyle(RowPressStyle())
                        .accessibilityAddTraits(e.id == current ? .isSelected : [])
                    }
                    if found.isEmpty {
                        Text(q.isEmpty ? "Exercises you log will appear here." : "Nothing you have logged matches “\(q)”.")
                            .font(.text(17, .regular))
                            .foregroundStyle(Color.againMuted)
                    }
                }
                .padding(.horizontal, Again.Page.margin)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .dialBackground()
        .calmMotion()
    }

    private func row(_ e: TrainedExercise) -> some View {
        ProgressRow(title: e.name, detail: e.sessions == 1 ? "1 session" : "\(e.sessions) sessions")
            .overlay(alignment: .trailing) {
                if e.id == current {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.againAccent)
                }
            }
    }

    private func matches(_ e: TrainedExercise, _ q: String) -> Bool {
        guard !q.isEmpty, !e.name.localizedCaseInsensitiveContains(q) else { return true }
        guard let info = store.info(e.name) else { return false }
        return info.matches(q) || info.equipment?.rawValue.localizedCaseInsensitiveContains(q) == true
    }
}
