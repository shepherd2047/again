import SwiftUI
import Charts

/// Progress tab: pick an exercise, see its best numbers, a trend chart and recent sessions,
/// then workouts per week.
struct ProgressTab: View {
    @Environment(Store.self) private var store
    @State private var chosen: String?
    @State private var metric: Metric = .e1rm

    enum Metric: Hashable { case e1rm, heaviest, volume }

    var body: some View {
        let names = store.trainedExercises
        let name = chosen.flatMap { c in names.first { $0 == c } } ?? names.first
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Progress")
                    .padding(.top, 16)
                    .padding(.horizontal, 24)

                if let name {
                    picker(names, selected: name)
                        .padding(.top, 14)
                    exercise(name)
                    weekly
                        .padding(.top, 30)
                } else {
                    emptyState.padding(.horizontal, 24)
                }
            }
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .dialBackground()
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-exercise"), i + 1 < args.count { chosen = args[i + 1] }
        }
        #endif
    }

    // MARK: Exercise chooser

    private func picker(_ names: [String], selected: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(names, id: \.self) { n in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { chosen = n }
                        } label: {
                            PillLabel(text: n, selected: n == selected)
                        }
                        .buttonStyle(.plain)
                        .id(n)
                        .accessibilityAddTraits(n == selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10) // room for the raised shadow
            }
            .scrollIndicators(.hidden)
            .onChange(of: selected) { withAnimation { proxy.scrollTo(selected, anchor: .center) } }
        }
    }

    // MARK: One exercise

    @ViewBuilder
    private func exercise(_ name: String) -> some View {
        let unit = store.settings.unit
        let sessions = store.sessions(name)
        let type = store.logType(name)
        let weighted = (type == .weightReps || type == .weightedBodyweight) && sessions.contains { $0.heaviest > 0 }
        let lowerIsBetter = !weighted && type == .assistedBodyweight
        let pts = points(sessions, weighted: weighted, type: type, unit: unit)
        VStack(alignment: .leading, spacing: 0) {
            if weighted {
                CapsuleSegments(options: [(Metric.e1rm, "Est. max"), (.heaviest, "Heaviest"), (.volume, "Volume")],
                                selection: $metric, height: 40)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }

            hero(pts, type: type, weighted: weighted, lowerIsBetter: lowerIsBetter, unit: unit)
                .padding(.horizontal, 24)
                .padding(.top, weighted ? 22 : 10)

            TrendChart(points: pts, lowerIsBetter: lowerIsBetter)
                .frame(height: 180)
                .padding(16)
                .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .accessibilityLabel("\(name) trend")

            HStack(alignment: .top, spacing: 12) {
                if weighted {
                    StatBlock(value: Fmt.number(unit.fromKg(sessions.map(\.bestE1RM).max() ?? 0).rounded()),
                              label: "est. max \(unit.rawValue)")
                    StatBlock(value: Fmt.number(unit.fromKg(sessions.map(\.heaviest).max() ?? 0)),
                              label: "heaviest \(unit.rawValue)")
                } else {
                    switch type {
                    case .duration:
                        StatBlock(value: Fmt.clock(Double(sessions.map(\.longestSeconds).max() ?? 0)), label: "longest")
                    case .distanceDuration:
                        StatBlock(value: Fmt.number(unit.fromMetres(sessions.map(\.furthestM).max() ?? 0)),
                                  label: "furthest \(unit.distanceLabel)")
                    case .assistedBodyweight:
                        StatBlock(value: Fmt.number(unit.fromKg(sessions.map(\.leastAssist).min() ?? 0)),
                                  label: "least assist \(unit.rawValue)")
                    default:
                        StatBlock(value: "\(sessions.map(\.bestReps).max() ?? 0)", label: "best reps")
                    }
                    StatBlock(value: "\(sessions.map(\.totalReps).max() ?? 0)", label: "most total reps")
                        .opacity(type.fields.contains(.reps) ? 1 : 0)
                }
                StatBlock(value: "\(sessions.count)", label: sessions.count == 1 ? "session" : "sessions")
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)

            SectionLabel(text: "Recent sessions")
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 10)
            recent(sessions, type: type, unit: unit)
                .padding(.horizontal, 16)
        }
    }

    /// Big number for the charted metric (best, or least for assisted lifts), unit on the
    /// baseline, change since the first session on the right.
    private func hero(_ pts: [TrendChart.Point], type: LogType, weighted: Bool, lowerIsBetter: Bool,
                      unit: WeightUnit) -> some View {
        let values = pts.map(\.value)
        let best = (lowerIsBetter ? values.min() : values.max()) ?? 0
        let isClock = !weighted && type == .duration
        let unitText: String = if weighted { unit.rawValue } else {
            switch type {
            case .duration: ""
            case .distanceDuration: unit.distanceLabel
            case .assistedBodyweight: "\(unit.rawValue) assist"
            default: "reps"
            }
        }
        let since: Text? = {
            guard let first = pts.first, let last = pts.last, pts.count > 1 else { return nil }
            let d = last.value - first.value
            let mag = isClock ? Fmt.clock(abs(d)) : Fmt.number(abs(d).rounded())
            let sign = d > 0 ? "+" : (d < 0 ? "−" : "±")
            let u = isClock ? "" : " \(unitText.split(separator: " ").first.map(String.init) ?? unitText)"
            return Text("\(sign)\(mag)\(u)").foregroundStyle(Color.tallyInk)
                + Text(" since \(first.date.formatted(.dateTime.month(.wide)))")
        }()
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(isClock ? Fmt.clock(best) : Fmt.number(best.rounded()))
                .font(.display(88).monospacedDigit())
                .tracking(-3.5)
                .foregroundStyle(Dial.heroFill)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !unitText.isEmpty {
                Text(unitText)
                    .font(.text(17))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let since {
                since
                    .font(.text(14).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func recent(_ sessions: [ExerciseSession], type: LogType, unit: WeightUnit) -> some View {
        let rows = Array(sessions.suffix(5).reversed())
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, s in
                if i > 0 { Hairline() }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(Fmt.dayMonth(s.date))
                        .font(.text(15))
                        .foregroundStyle(Color.tallyMuted)
                        .frame(width: 64, alignment: .leading)
                    Text(s.sets.map { Lift.text($0, type, unit, compact: true) }.joined(separator: "   "))
                        .font(.text(15, .semibold).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
            }
        }
        .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func points(_ sessions: [ExerciseSession], weighted: Bool, type: LogType, unit: WeightUnit) -> [TrendChart.Point] {
        sessions.map { s in
            let v: Double = if !weighted {
                switch type {
                case .duration: Double(s.longestSeconds)
                case .distanceDuration: unit.fromMetres(s.furthestM)
                case .assistedBodyweight: unit.fromKg(s.leastAssist)
                default: Double(s.bestReps)
                }
            } else {
                switch metric {
                case .e1rm: unit.fromKg(s.bestE1RM)
                case .heaviest: unit.fromKg(s.heaviest)
                case .volume: unit.fromKg(s.volume)
                }
            }
            return .init(id: s.workoutID, date: s.date, value: v)
        }
    }

    // MARK: Workouts per week

    private var weekly: some View {
        let counts = store.weeklyCounts(12)
        let top = max(counts.max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "Workouts per week", trailing: "This week · \(counts.last ?? 0)")
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(counts.enumerated()), id: \.offset) { i, c in
                        let current = i == counts.count - 1
                        Capsule()
                            .fill(current && c > 0 ? Color.tallyAccent
                                  : c == 0 ? Color.tallyTickMinor : Color.tallyInk)
                            .shadow(color: current && c > 0 ? Color.tallyAccent.opacity(0.5) : .clear, radius: 6)
                            .frame(width: 6, height: c == 0 ? 6 : max(10, CGFloat(c) / CGFloat(top) * 64))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 64, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Workouts per week, last 12 weeks: \(counts.map(String.init).joined(separator: ", "))")
                HStack {
                    Text("12 weeks ago")
                    Spacer()
                    Text("Now")
                }
                .font(.text(12))
                .foregroundStyle(Color.tallyMuted)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing to chart yet")
                .font(.display(19))
                .foregroundStyle(Color.tallyInk)
            Text("Finish a workout and each exercise gets its own trend: estimated max, heaviest set and volume.")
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
}

/// Ink line with a faint area fill, drawn for a well. The latest point is an accent dot with a
/// dashed drop line; the best point (the minimum when lower is better) carries its value.
struct TrendChart: View {
    struct Point: Identifiable {
        var id: UUID
        var date: Date
        var value: Double
    }
    let points: [Point]
    var lowerIsBetter = false

    var body: some View {
        let values = points.map(\.value)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let span = max(hi - lo, abs(hi) * 0.05, 1)
        let floor = lo - span * 0.2
        let domain = floor...(hi + span * 0.3)
        let best = (lowerIsBetter ? points.min { $0.value < $1.value } : points.max { $0.value < $1.value })?.id
        let latest = points.last?.id
        Chart(points) { p in
            AreaMark(x: .value("Date", p.date), yStart: .value("Floor", floor), yEnd: .value("Value", p.value))
                .foregroundStyle(LinearGradient(colors: [Color.tallyInk.opacity(0.10), Color.tallyInk.opacity(0)],
                                                startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Date", p.date), y: .value("Value", p.value))
                .foregroundStyle(Color.tallyInk)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            if p.id == latest {
                RuleMark(x: .value("Date", p.date), yStart: .value("Floor", floor), yEnd: .value("Value", p.value))
                    .foregroundStyle(Color.tallyAccent)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .foregroundStyle(Color.tallyAccent)
                    .symbolSize(60)
                    .shadow(color: Color.tallyAccent.opacity(0.7), radius: 5)
            }
            if p.id == best {
                PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                    .foregroundStyle(p.id == latest ? Color.tallyAccent : Color.tallyInk)
                    .symbolSize(p.id == latest ? 60 : 30)
                    .annotation(position: .top, spacing: 6) {
                        Text(Fmt.number(p.value.rounded()))
                            .font(.text(12, .semibold).monospacedDigit())
                            .foregroundStyle(Color.tallyInk)
                    }
            }
        }
        .chartYScale(domain: domain)
        .chartXScale(range: .plotDimension(padding: 12))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisTick(centered: true, length: 10, stroke: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .foregroundStyle(Color.tallyTickMajor)
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(.text(12))
                    .foregroundStyle(Color.tallyMuted)
            }
        }
        .chartYAxis(.hidden)
    }
}
