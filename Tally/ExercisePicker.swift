import SwiftUI
import UIKit

/// Add-exercise sheet. Opens on recent sessions (repeat one with "Add all"), then browse by
/// body part, or search. Several can be picked; custom exercises can be created.
struct ExercisePicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let onAdd: ([String]) -> Void
    /// Where "Add all" goes: straight into the live workout (true) or through `onAdd` (false).
    /// nil = into the live workout when one is running.
    let addAllToWorkout: Bool?

    @State private var selected: [String]
    /// False for the first moment after the sheet is asked for; see `body`.
    @State private var showsContent = false

    init(preselected: [String] = [], addAllToWorkout: Bool? = nil, onAdd: @escaping ([String]) -> Void) {
        self.onAdd = onAdd
        self.addAllToWorkout = addAllToWorkout
        _selected = State(initialValue: preselected)
    }

    var body: some View {
        // The sheet goes up empty (just its background) and the list is built 50 ms later, once the
        // slide has started. Building the list first froze the app for about 150 ms on an iPhone 15
        // Pro Max before anything moved; an empty sheet starts in about 60 ms, and the system's slide
        // keeps running while the list is built. Waiting only one run-loop turn is not enough: the
        // list is then still built before the first frame of the slide.
        ZStack {
            if showsContent {
                NavigationStack {
                    PickerScreen(bodyPart: nil, selected: $selected, close: { dismiss() }, addAll: addAll)
                        .navigationDestination(for: BodyPart.self) { bp in
                            PickerScreen(bodyPart: bp, selected: $selected, close: { dismiss() }, addAll: addAll)
                        }
                }
                .overlay(alignment: .bottom) { cta }
            } else {
                Color.clear
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(50))
            showsContent = true
        }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: selected.isEmpty)
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
        .presentationDragIndicator(.visible)
        .presentationBackground { DialBackground() }
    }

    @ViewBuilder private var cta: some View {
        if !selected.isEmpty {
            VStack(spacing: 0) {
                LinearGradient(colors: [Dial.bgBottom.opacity(0), Dial.bgBottom], startPoint: .top, endPoint: .bottom)
                    .frame(height: 28)
                    .allowsHitTesting(false)
                BigButton(title: selected.count == 1 ? "Add 1 exercise" : "Add \(selected.count) exercises") {
                    onAdd(selected)
                    dismiss()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
                .background(Dial.bgBottom)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func addAll(_ s: RecentSession) {
        let names = s.exercises.map(\.name)
        let extra = selected.filter { n in !names.contains { $0.caseInsensitiveCompare(n) == .orderedSame } }
        if addAllToWorkout ?? (store.active != nil) {
            store.addExercises(fromSession: s.workout, extra: extra)
        } else {
            onAdd(names + extra)
        }
        dismiss()
    }
}

// MARK: - One screen (root, or a pushed body part)

private struct PickerScreen: View {
    @Environment(Store.self) private var store
    /// nil = the root screen (Recent / Body part); else the pushed body-part list.
    let bodyPart: BodyPart?
    @Binding var selected: [String]
    let close: () -> Void
    let addAll: (RecentSession) -> Void

    enum Mode: Hashable { case recent, bodyPart }

    @State private var query = ""
    @State private var mode: Mode = .recent
    @State private var equipment: Equipment?
    @State private var creating = false
    @State private var newName = ""
    @FocusState private var searchFocused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Exercises in scope: everything, or this body part (no body part counts as Other).
    private var scope: [ExerciseInfo] {
        guard let bodyPart else { return store.allExercises }
        return store.allExercises.filter { ($0.bodyPart ?? .other) == bodyPart }
    }

    var body: some View {
        let scope = self.scope
        VStack(spacing: 0) {
            header(count: scope.count)
                .padding(.top, 14)

            searchField(count: scope.count)
                .padding(.horizontal, 16)
                .padding(.top, 8)

            if trimmed.isEmpty {
                if bodyPart == nil {
                    WellSwitch(options: [(Mode.recent, "Recent"), (.bodyPart, "Body part")],
                               selection: Binding(get: { mode }, set: { if let m = $0 { mode = m } }),
                               fontSize: 15, horizontalPadding: 12)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                } else {
                    let filters = Self.filters(for: scope)
                    if filters.count > 1 {
                        WellSwitch(options: filters.map { ($0, $0.rawValue) }, selection: $equipment,
                                   allowsClear: true, fontSize: 13.5, horizontalPadding: 8)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                    }
                }
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !trimmed.isEmpty {
                        searchResults(scope)
                    } else if let bodyPart {
                        bodyPartList(bodyPart, scope)
                    } else if mode == .recent {
                        recent
                    } else {
                        bodyPartGrid
                    }
                }
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .toolbar(.hidden, for: .navigationBar)
        .dialBackground()
        .alert("New exercise", isPresented: $creating) {
            TextField("Name", text: $newName)
            Button("Create") { create(newName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(bodyPart.map { "Added to \($0.rawValue) and selected." } ?? "Added to your list and selected.")
        }
    }

    // MARK: Header and search

    @ViewBuilder private func header(count: Int) -> some View {
        HStack(spacing: 12) {
            if let bodyPart {
                BackLink(title: "Add exercise")
                (Text(bodyPart.rawValue).font(.display(32)).tracking(-0.96).foregroundStyle(Color.tallyInk)
                    + Text("  \(count)").font(.text(15)).foregroundStyle(Color.tallyMuted))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text("Add exercise")
                    .font(.display(32))
                    .tracking(-0.96)
                    .foregroundStyle(Color.tallyInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            RaisedButton(title: "Cancel", action: close)
        }
        .frame(height: 56)
        .padding(.leading, bodyPart == nil ? 24 : 16)
        .padding(.trailing, 16)
    }

    private func searchField(count: Int) -> some View {
        let prompt = bodyPart.map { "Search \(count) \($0.rawValue.lowercased()) exercises" } ?? "Search \(count) exercises"
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.tallyMuted)
            TextField("", text: $query, prompt: Text(prompt).foregroundStyle(Color.tallyMuted))
                .font(.text(17))
                .foregroundStyle(Color.tallyInk)
                .tint(Color.tallyAccent)
                .focused($searchFocused)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { if canCreate { create(trimmed) } }
            if !query.isEmpty {
                Button { query = "" } label: {
                    ZStack {
                        Circle().fill(Color.tallyTickMinor)
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(PickerColor.onInk)
                    }
                    .frame(width: 20, height: 20)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, query.isEmpty ? 16 : 8)
        .frame(height: 48)
        .well(Capsule())
    }

    // MARK: Recent

    @ViewBuilder private var recent: some View {
        let sessions = store.recentSessions(limit: 6)
        if sessions.isEmpty {
            Text("Your recent workouts will show here.")
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .padding(.horizontal, 24)
                .padding(.top, 20)
            bodyPartGrid
        } else {
            ForEach(sessions) { s in
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(s.workout.name)
                            .font(.display(20))
                            .tracking(-0.2)
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                        Text(RelDay.text(s.workout.start, weekday: true))
                            .font(.text(14))
                            .foregroundStyle(Color.tallyMuted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Spacer(minLength: 8)
                    RaisedButton(title: "Add all \(s.exercises.count)", symbol: "plus") { addAll(s) }
                        .accessibilityLabel("Add all \(s.exercises.count) from \(s.workout.name)")
                }
                .padding(.leading, 24)
                .padding(.trailing, 16)
                .padding(.top, 24)
                .padding(.bottom, 10)

                card(s.exercises) { e in
                    let top = topSet(e.sets, store.logType(e.name))
                    return row(e.name, line2: top.map { inked(perf($0, e.name), " · " + setsText(e.sets.count)) }
                        ?? Text(setsText(e.sets.count)))
                }
            }
        }
    }

    private func setsText(_ n: Int) -> String { n == 1 ? "1 set" : "\(n) sets" }

    // MARK: Body part grid

    @ViewBuilder private var bodyPartGrid: some View {
        let summary = store.bodyPartSummary()
        SectionLabel(text: "Body part", trailing: "Last trained · exercises")
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 10)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(BodyPart.allCases.filter { (summary[$0]?.count ?? 0) > 0 }) { bp in
                let info = summary[bp]
                NavigationLink(value: bp) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(bp.rawValue)
                            .font(.display(19))
                            .tracking(-0.2)
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        HStack(spacing: 6) {
                            Text(info?.last.map { RelDay.text($0) } ?? "Not done yet")
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(info?.count ?? 0)").monospacedDigit()
                        }
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 74)
                    .raised(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint("\(info?.count ?? 0) exercises")
            }
            Button {
                newName = ""
                creating = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .bold))
                    Text("Create your own").font(.text(15, .semibold))
                }
                .foregroundStyle(Color.tallyInk)
                .frame(maxWidth: .infinity)
                .frame(height: 74)
                .well(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(PressStyle())
        }
        .padding(.horizontal, 16)
    }

    // MARK: Body-part list

    /// Filter buckets: Smith machine counts as Machine, EZ and trap bar as Barbell; the rest has none.
    static func bucket(_ e: Equipment?) -> Equipment? {
        switch e {
        case .barbell, .ezBar, .trapBar: .barbell
        case .machine, .smithMachine: .machine
        case .dumbbell: .dumbbell
        case .cable: .cable
        case .bodyweight: .bodyweight
        default: nil
        }
    }

    static func filters(for list: [ExerciseInfo]) -> [Equipment] {
        let present = Set(list.compactMap { bucket($0.equipment) })
        return [Equipment.barbell, .dumbbell, .cable, .machine, .bodyweight].filter(present.contains).prefix(5).map { $0 }
    }

    @ViewBuilder private func bodyPartList(_ bp: BodyPart, _ scope: [ExerciseInfo]) -> some View {
        let usage = store.stats.usage
        let visible = equipment.map { eq in scope.filter { Self.bucket($0.equipment) == eq } } ?? scope
        let done = visible.filter { usage[$0.id] != nil }
            .sorted { (usage[$0.id]?.last ?? .distantPast) > (usage[$1.id]?.last ?? .distantPast) }
        let rest = visible.filter { usage[$0.id] == nil }
        let groups: [(String, [ExerciseInfo])] = Equipment.allCases.compactMap { eq in
            let items = rest.filter { ($0.equipment ?? .other) == eq }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return items.isEmpty ? nil : (eq.rawValue, items)
        }

        if !done.isEmpty {
            label("You've done")
            card(done) { e in doneRow(e) }
        }
        ForEach(groups, id: \.0) { title, items in
            label(title, trailing: "\(items.count)")
            card(items) { e in
                row(e.name, line2: Text(equipmentLine(e)))
            }
        }
        if visible.isEmpty {
            Text("Nothing here with this filter.")
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .padding(.horizontal, 24)
                .padding(.top, 24)
        }
    }

    /// "Barbell · Upper back, lats"
    private func equipmentLine(_ e: ExerciseInfo) -> String {
        var parts: [String] = [e.equipment?.rawValue ?? "Custom"]
        let muscles = (e.primaryMuscles ?? []).joined(separator: ", ")
        if !muscles.isEmpty { parts.append(muscles.prefix(1).uppercased() + muscles.dropFirst()) }
        return parts.joined(separator: " · ")
    }

    // MARK: Search

    private var canCreate: Bool {
        !trimmed.isEmpty && !store.allExercises.contains {
            $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
                || ($0.aliases ?? []).contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        }
    }

    /// 0 name prefix, 1 word prefix, 2 alias, 3 anything else that matches.
    private func rank(_ e: ExerciseInfo, _ q: String) -> Int {
        let name = e.name.lowercased()
        if name.hasPrefix(q) { return 0 }
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if words.contains(where: { $0.hasPrefix(q) }) { return 1 }
        if (e.aliases ?? []).contains(where: { $0.localizedCaseInsensitiveContains(q) }) { return 2 }
        return 3
    }

    @ViewBuilder private func searchResults(_ scope: [ExerciseInfo]) -> some View {
        let q = trimmed.lowercased()
        let usage = store.stats.usage
        let ranked = scope.filter { $0.matches(trimmed) }
            .map { (e: $0, r: rank($0, q)) }
        let done = ranked.filter { usage[$0.e.id] != nil }
            .sorted { $0.r != $1.r ? $0.r < $1.r
                : (usage[$0.e.id]?.last ?? .distantPast) > (usage[$1.e.id]?.last ?? .distantPast) }
            .map(\.e)
        let more = ranked.filter { usage[$0.e.id] == nil }
            .sorted { $0.r != $1.r ? $0.r < $1.r
                : $0.e.name.localizedCaseInsensitiveCompare($1.e.name) == .orderedAscending }
            .map(\.e)

        if !done.isEmpty {
            label("You've done")
            card(done) { e in doneRow(e) }
        }
        if !more.isEmpty {
            label("More matches", trailing: "\(more.count)")
            card(more) { e in
                let parts = [e.bodyPart?.rawValue, e.equipment?.rawValue].compactMap { $0 }
                return row(e.name, line2: Text(parts.isEmpty ? "Custom" : parts.joined(separator: " · ")))
            }
        }
        if canCreate {
            Button { create(trimmed) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("+ Create “\(trimmed)”")
                            .font(.display(17))
                            .tracking(-0.17)
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                        Text(createDetail)
                            .font(.text(14))
                            .foregroundStyle(Color.tallyMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .frame(height: 66)
                .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 16)
            .padding(.top, done.isEmpty && more.isEmpty ? 24 : 20)
        }
    }

    private var createDetail: String {
        let tags = [bodyPart?.rawValue, equipment?.rawValue].compactMap { $0 }
        return tags.isEmpty ? "New custom exercise" : "New custom exercise · " + tags.joined(separator: " · ")
    }

    private func create(_ raw: String) {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var name = t.prefix(1).uppercased() + t.dropFirst()
        if let existing = store.info(name) {
            name = existing.name
        } else {
            store.addCustomExercise(ExerciseInfo(name: name, bodyPart: bodyPart, equipment: equipment))
        }
        if !selected.contains(name) { selected.append(name) }
        query = ""
    }

    // MARK: Shared pieces

    private func label(_ text: String, trailing: String? = nil) -> some View {
        SectionLabel(text: text, trailing: trailing)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 10)
    }

    /// One raised card with a row per item, 1 px separators between rows.
    private func card<T, Row: View>(_ items: [T], @ViewBuilder row: @escaping (T) -> Row) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                if i > 0 { Hairline() }
                row(item)
            }
        }
        .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 16)
    }

    /// Row for an exercise done before: "70 kg × 8 · Yesterday".
    private func doneRow(_ e: ExerciseInfo) -> some View {
        let line2: Text = store.lastPerformance(e.name).map {
            inked(perf($0.topSet, e.name), " · " + RelDay.text($0.date))
        } ?? Text(store.lastDone(e.name).map { RelDay.text($0) } ?? "")
        return row(e.name, line2: line2)
    }

    private func row(_ name: String, line2: Text) -> some View {
        PickRow(name: name, line2: line2, on: selected.contains(name)) {
            withAnimation(.snappy(duration: 0.2)) {
                if let i = selected.firstIndex(of: name) { selected.remove(at: i) } else { selected.append(name) }
            }
        }
    }

    /// Ink value followed by sub text.
    private func inked(_ value: String, _ rest: String) -> Text {
        Text(value).foregroundStyle(Color.tallyInk) + Text(rest)
    }

    /// "140 kg × 5", bodyweight as "BW × 10".
    private func perf(_ s: SetEntry, _ name: String) -> String {
        let type = store.logType(name)
        let reps = s.reps.map(String.init) ?? "–"
        switch type {
        case .reps: return "BW × \(reps)"
        case .weightedBodyweight, .assistedBodyweight:
            return (s.weightKg ?? 0) > 0 ? Lift.text(s, type, store.settings.unit) : "BW × \(reps)"
        default: return Lift.text(s, type, store.settings.unit)
        }
    }
}

// MARK: - Row

private enum PickerColor {
    /// Check mark on the ink circle: the page background colour.
    static let onInk = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x111215) : UIColor(hex: 0xF6F5F1) })
}

private struct PickRow: View {
    let name: String
    let line2: Text
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(name)
                        .font(.display(17))
                        .tracking(-0.17)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    line2
                        .font(.text(14).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                SelectDot(on: on)
                    .frame(width: 44, height: 44)
            }
            .padding(.leading, 20)
            .padding(.trailing, 13)
            .frame(height: 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

private struct SelectDot: View {
    let on: Bool

    var body: some View {
        ZStack {
            if on {
                Circle()
                    .fill(Color.tallyInk)
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PickerColor.onInk)
            } else {
                Color.clear
                    .well(Circle())
                    .overlay(Circle().strokeBorder(Color.tallyTickMinor, lineWidth: 1.5))
            }
        }
        .frame(width: 30, height: 30)
    }
}

// MARK: - Well switch

/// Segmented control in a well; the chosen segment is a knob. With `allowsClear`, tapping the
/// chosen segment clears it.
private struct WellSwitch<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T?
    var allowsClear = false
    var fontSize: CGFloat = 15
    var horizontalPadding: CGFloat = 8

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selection = on && allowsClear ? nil : value
                    }
                } label: {
                    Text(title)
                        .font(.text(fontSize, on ? .semibold : .medium))
                        .foregroundStyle(on ? Color.tallyOnKnob : Color.tallyMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, horizontalPadding)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background { if on { Color.clear.knob(Capsule()) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .well(Capsule())
    }
}
