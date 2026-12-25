import SwiftUI

/// Add exercises (design A01-A12): search, two filters, recent ones, or whole workouts. Tapping a row
/// selects it, numbered in the order tapped; only the button at the bottom hands the choice over.
struct ExercisePicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// "Adding to Upper Body": the template that gets them. Nil elsewhere.
    let addingTo: String?
    /// The exercises already where these go; "Add all" leaves them out. Nil means the live workout's.
    let already: [String]?
    let onAdd: ([String]) -> Void

    @State private var selected: [String]
    @State private var query = ""
    @State private var bodyPart: BodyPart?
    @State private var equipment: Equipment?
    /// The list grouped by past workout (A10).
    @State private var byWorkout = false
    /// Chosen ones repeated on top. Taken when a search ends, not on every tap: a row that
    /// appears above the list would move the list under the finger.
    @State private var onTop: [String]
    /// Just created: only the selection is shown until the search or a filter changes (A05).
    @State private var created = false
    @State private var creating = false
    @State private var filter: Filter?
    @State private var lists = PickerLists()
    @State private var added = false
    @FocusState private var searching: Bool

    private enum Filter: String, Identifiable {
        case bodyPart, equipment
        var id: String { rawValue }
    }

    init(preselected: [String] = [], addingTo: String? = nil, already: [String]? = nil,
         onAdd: @escaping ([String]) -> Void) {
        self.onAdd = onAdd
        self.addingTo = addingTo
        self.already = already
        _selected = State(initialValue: preselected)
        _onTop = State(initialValue: preselected)
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isFiltered: Bool { bodyPart != nil || equipment != nil }
    private var isSearch: Bool { !trimmed.isEmpty || isFiltered }

    var body: some View {
        let _ = lists.update(store, query: trimmed, bodyPart: bodyPart, equipment: equipment)
        let noMatches = isSearch && !created && lists.results.isEmpty
        NavigationStack {
            VStack(spacing: 0) {
                header.padding(.horizontal, 22)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        searchField.padding(.top, 6)
                        if let addingTo {
                            Text("Adding to \(addingTo)")
                                .font(.text(14)).foregroundStyle(Color.tallyMuted).lineLimit(2)
                                .padding(.top, 6)
                        }
                        filters.padding(.top, addingTo == nil ? 6 : 0)
                        content
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                if !noMatches || !selected.isEmpty {
                    BigButton(title: addTitle, enabled: !selected.isEmpty, action: add)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                }
            }
            .dialBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $creating) {
                NewExerciseView(name: trimmed, bodyPart: bodyPart, equipment: equipment) { name, isNew in
                    if index(name) == nil { selected.append(name) }
                    created = isNew
                    if !isNew {
                        // The search found nothing; leaving it would show "No matches" over the choice.
                        query = ""
                        bodyPart = nil
                        equipment = nil
                        byWorkout = false
                        onTop = selected
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.tallyBackground)
        .sheet(item: $filter) { f in
            switch f {
            case .bodyPart:
                ChoiceSheet(title: "Body part", options: [(nil, "All")] + BodyPart.allCases.map { ($0, $0.rawValue) },
                            selection: bodyPart) { bodyPart = $0 }
            case .equipment:
                ChoiceSheet(title: "Equipment", options: [(nil, "All")] + Equipment.allCases.map { ($0, $0.rawValue) },
                            selection: equipment) { equipment = $0 }
            }
        }
        .onChange(of: trimmed) { created = false }
        .onChange(of: bodyPart) { created = false }
        .onChange(of: equipment) { created = false }
        .onChange(of: isSearch) { _, on in if !on { onTop = selected } }
    }

    // MARK: Top

    private var header: some View {
        ZStack {
            Text("Exercises").font(.bounded(17, .bold)).foregroundStyle(Color.tallyInk).accessibilityAddTraits(.isHeader)
            HStack {
                // The workouts are a second page of the same list; Cancel here would lose the choice.
                if byWorkout, !isSearch {
                    BackButton { byWorkout = false; onTop = selected }
                } else {
                    Button { dismiss() } label: {
                        Text("Cancel").font(.bounded(17)).foregroundStyle(Color.tallyAccent)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(RowPressStyle())
                }
                Spacer()
            }
        }
        .frame(height: 48)
        .padding(.top, 10)
    }

    private var searchField: some View {
        NameField(label: "Search exercises", prompt: "Name or equipment", text: $query, focus: $searching)
            .autocorrectionDisabled()
            .overlay(alignment: .trailing) {
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(width: 48, height: 70)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPressStyle())
                    .accessibilityLabel("Clear search")
                }
            }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 0) {
            PairStack {
                filterButton(bodyPart?.rawValue ?? "Body part", "Body part") { filter = .bodyPart }
                if !ScreenFit.isLarge { Spacer(minLength: 8) }
                filterButton(equipment?.rawValue ?? "Equipment", "Equipment") { filter = .equipment }
            }
            if isFiltered {
                SheetTextButton(title: "Clear filters") { bodyPart = nil; equipment = nil }
            }
        }
    }

    private func filterButton(_ title: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { searching = false; action() } label: {
            HStack(spacing: 5) {
                Text(title).font(.strong(17))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(Color.tallyAccent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(title == label ? "\(label), all" : "\(label), \(title)")
    }

    // MARK: Lists

    @ViewBuilder private var content: some View {
        if created {
            heading("Selected")
            rows(selected, in: "selected")
            note("Added to your exercise library.").padding(.top, 8)
        } else if isSearch {
            if lists.results.isEmpty {
                heading("No matches")
                note("Try a different search or add your own exercise.")
                BigButton(title: trimmed.isEmpty ? "Create exercise" : "Create “\(trimmed)”") { create() }
                    .padding(.top, 14)
            } else {
                heading("Results")
                rows(lists.results, in: "results")
                createButton
            }
        } else if byWorkout {
            ForEach(lists.sessions) { session($0) }
        } else {
            if !onTop.isEmpty {
                heading("Selected")
                rows(onTop, in: "selected")
            }
            if lists.sessions.isEmpty {
                heading("Recent")
                note("Exercises from your workouts will appear here.")
            } else {
                heading("Recent", button: "By workout", leads: true) { byWorkout = true }
                rows(lists.recent, in: "recent")
            }
            heading("All exercises")
            rows(lists.all, in: "all")
            createButton
        }
    }

    @ViewBuilder private func session(_ s: RecentSession) -> some View {
        let there = already ?? (addingTo == nil ? store.active?.exercises.map(\.name) : nil) ?? []
        let missing = store.missing(s.exercises, from: selected + there)
        heading(s.workout.name, button: missing.isEmpty ? "All added" : "Add all \(missing.count)",
                enabled: !missing.isEmpty) { selected += missing }
        Text("\(s.workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · Recent workout")
            .font(.text(14)).foregroundStyle(Color.tallyMuted)
            .padding(.top, 4)
            .padding(.bottom, 4)
        rows(s.exercises, in: s.id.uuidString)
    }

    private func heading(_ text: String, button: String? = nil, leads: Bool = false, enabled: Bool = true,
                         action: @escaping () -> Void = {}) -> some View {
        PairStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.display(21, .bold)).tracking(-0.52)
                .foregroundStyle(Color.tallyInk)
                .accessibilityAddTraits(.isHeader)
            if !ScreenFit.isLarge { Spacer(minLength: 0) }
            if let button {
                Button(action: action) {
                    HStack(spacing: 5) {
                        Text(button).font(.strong(17))
                        if leads { Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)) }
                    }
                    .foregroundStyle(enabled ? Color.tallyAccent : Color.tallyDisabled)
                    .contentShape(Rectangle().inset(by: -12))
                }
                .buttonStyle(RowPressStyle())
                .disabled(!enabled)
                .fixedSize()
                .accessibilityLabel(leads ? button : "\(button), \(text)")
            }
        }
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.text(17, .regular)).lineSpacing(3).foregroundStyle(Color.tallyMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var createButton: some View {
        BigButton(title: "Create exercise", fill: .ink) { create() }.padding(.top, 10)
    }

    /// The same exercise can stand in several sections of one lazy list, so the section is part of its id.
    private func rows(_ names: [String], in section: String) -> some View {
        ForEach(names.map { RowID(section: section, name: $0) }, id: \.self) { row in
            PickRow(name: row.name, detail: lists.detail(row.name), order: index(row.name).map { $0 + 1 }) { toggle(row.name) }
        }
    }

    private struct RowID: Hashable {
        var section: String
        var name: String
    }

    // MARK: Choosing

    /// The same exercise written another way counts as selected too.
    private func index(_ name: String) -> Int? {
        let k = lists.key(name)
        return selected.firstIndex { lists.key($0) == k }
    }

    private func toggle(_ name: String) {
        if let i = index(name) { selected.remove(at: i) } else { selected.append(name) }
    }

    private var addTitle: String {
        switch selected.count {
        case 0: "Add exercises"
        case 1: "Add 1 exercise"
        default: "Add \(selected.count) exercises"
        }
    }

    private func add() {
        guard !added else { return }
        added = true
        onAdd(selected)
        dismiss()
    }

    private func create() {
        searching = false
        creating = true
    }
}

/// What the picker lists, worked out only when the search or the history changes, not per redraw.
@MainActor
private final class PickerLists {
    private(set) var all: [String] = []
    private(set) var recent: [String] = []
    private(set) var sessions: [RecentSession] = []
    private(set) var results: [String] = []
    private(set) var key: (String) -> String = { $0 }
    private var details: [String: String] = [:]
    private var baseKey = "", searchKey = ""

    func update(_ store: Store, query: String, bodyPart: BodyPart?, equipment: Equipment?) {
        // Registers observation even when nothing is worked out again.
        let base = "\(store.finished.count)|\(store.customExercises.count)|\(store.historyVersion)"
        if base != baseKey {
            baseKey = base
            searchKey = ""
            key = Store.exerciseKeys(store.customExercises)
            sessions = store.recentSessions()
            recent = store.recentExercises()
            let infos = store.allExercises
            all = infos.map(\.name).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            details = [:]
            for e in infos {
                details[key(e.name)] = [e.equipment?.rawValue, e.bodyPart?.rawValue].compactMap { $0 }.joined(separator: " · ")
            }
        }
        let search = "\(query)|\(bodyPart?.rawValue ?? "")|\(equipment?.rawValue ?? "")"
        guard search != searchKey else { return }
        searchKey = search
        results = store.searchExercises(query, bodyPart: bodyPart, equipment: equipment).map(\.name)
    }

    /// "Barbell · Chest"
    func detail(_ name: String) -> String { details[key(name)] ?? "" }
}

private struct PickRow: View {
    let name: String
    let detail: String
    /// Its place in the selection, from 1.
    let order: Int?
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.strong(17)).foregroundStyle(Color.tallyInk).multilineTextAlignment(.leading)
                    if !detail.isEmpty { Text(detail).font(.text(14)).foregroundStyle(Color.tallyMuted) }
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Image(systemName: order == nil ? "plus" : "checkmark").font(.system(size: 13, weight: .semibold))
                    if let order { Text("\(order)").font(.text(16).monospacedDigit()) }
                }
                .foregroundStyle(Color.tallyAccent)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 69)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail, order.map { "number \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(order == nil ? .isButton : [.isButton, .isSelected])
    }
}

/// "‹ Back", "‹ History": blue, in a 48 pt bar.
struct BackButton: View {
    var title = "Back"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold))
                Text(title).font(.bounded(17))
            }
            .foregroundStyle(Color.tallyAccent)
            .frame(minWidth: 44, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(title == "Back" ? title : "Back to \(title)")
    }
}
