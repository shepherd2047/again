import SwiftUI

/// A finished workout (design H06-H08, H11, H12, H14, L07, F09): every set beside the one from the
/// time before, and what can be done with it.
struct WorkoutDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workoutID: UUID
    var backTitle: String
    /// Told its name once it is gone from disk, just before the page closes.
    var onDelete: (String) -> Void = { _ in }

    @State private var panel: Panel?
    /// What a choice in the menu leads to, once the sheet has gone.
    @State private var next: Next?
    @State private var editing: Workout?
    /// Just deleted: still drawn while the sheet and the page slide away.
    @State private var gone: Workout?
    @State private var busy = false
    @State private var rows = VisibleSets()

    enum Panel: Identifiable, Equatable {
        case more, delete, deleteFailed, saved(String), saveFailed, readOnly(String)
        /// One sheet whose page changes.
        var id: String { "panel" }
    }
    enum Next { case edit, repeatIt, deleted }

    /// More sets than fit on the screen: the pinned heading says which ones are in sight.
    static func isLong(_ e: ExerciseEntry) -> Bool { e.sets.count > 8 }

    private var shown: Workout? { store.workout(workoutID) ?? gone }

    var body: some View {
        Group {
            if let w = shown {
                content(w)
            } else {
                HStack { BackButton(title: backTitle) { dismiss() }; Spacer() }
                    .padding(.horizontal, 22)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $panel, onDismiss: follow) { p in
            if let w = shown {
                VStack(alignment: .leading, spacing: 10) { panelView(p, w) }
                    .fittedSheet()
                    .interactiveDismissDisabled(busy)
            }
        }
        .fullScreenCover(item: $editing) { w in
            WorkoutEditor(workout: w) { name in onDelete(name); dismiss() }
        }
    }

    private func content(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let events = Set(store.records.events(w.id).map(\.set.id))
        let oneEach = w.exercises.count > 1 && w.exercises.allSatisfy { $0.sets.count == 1 }
        let onlyLong = w.exercises.count == 1 && Self.isLong(w.exercises[0])
        return VStack(spacing: 0) {
            HStack {
                BackButton(title: backTitle) { dismiss() }
                Spacer()
                Button { panel = .more } label: { MoreDots() }
                    .buttonStyle(RowPressStyle())
                    .accessibilityLabel("Workout options")
            }
            .frame(height: 48)
            .padding(.horizontal, 22)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    ScreenTitle(text: w.name.isEmpty ? "Workout" : w.name).padding(.top, 12)
                    Text(w.facts(sets: !onlyLong))
                        .font(.text(14).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                        .padding(.top, 20)
                        .padding(.bottom, oneEach ? 4 : 0)
                    if oneEach {
                        ForEach(w.exercises) { e in singleRow(e, isPR: events.contains(e.sets[0].id), unit: unit) }
                    } else {
                        ForEach(w.exercises) { e in exercise(e, w, events: events, unit: unit) }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { rows.bottom = $0 }
        }
    }

    @ViewBuilder
    private func exercise(_ e: ExerciseEntry, _ w: Workout, events: Set<UUID>, unit: WeightUnit) -> some View {
        let type = store.logType(e.name)
        let last = store.earlierSets(e.name, before: w)
        let long = Self.isLong(e)
        Section {
            if !e.note.isEmpty {
                Text(e.note)
                    .font(.text(14)).foregroundStyle(Color.tallyMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            ForEach(Array(e.sets.enumerated()), id: \.element.id) { i, s in
                HistorySetRow(number: i + 1, set: s, type: type, unit: unit,
                              last: i < last.count ? last[i] : nil, comparable: !last.isEmpty,
                              rpe: !events.contains(s.id))
                    .modifier(TrackedRow(on: long, exercise: e.id, index: i, rows: rows))
                if events.contains(s.id) { RecordBar(set: s, type: type, unit: unit) }
            }
        } header: {
            VStack(alignment: .leading, spacing: 10) {
                Text(e.name)
                    .font(.display(21, .bold)).tracking(-0.52)
                    .foregroundStyle(Color.tallyInk)
                    .fixedSize(horizontal: false, vertical: true)
                if long { SetRangeLabel(exercise: e.id, count: e.sets.count, rows: rows) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
            .padding(.bottom, long ? 4 : 10)
            .background(Color.tallyBackground)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { if long { rows.setTop($0, e.id) } }
        }
    }

    /// An exercise with one set in a workout of such: name, values, "1 set".
    @ViewBuilder
    private func singleRow(_ e: ExerciseEntry, isPR: Bool, unit: WeightUnit) -> some View {
        let s = e.sets[0]
        let type = store.logType(e.name)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(e.name).font(.strong(17)).foregroundStyle(Color.tallyInk)
                Text([Lift.text(s, type, unit), isPR ? nil : s.rpe.map { "RPE \(Fmt.number($0))" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.text(14).monospacedDigit()).foregroundStyle(Color.tallyMuted)
                if !e.note.isEmpty { Text(e.note).font(.text(14)).foregroundStyle(Color.tallyMuted) }
            }
            Spacer(minLength: 0)
            Text("1 set").font(.text(16)).foregroundStyle(Color.tallyAccent)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 69)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
        if isPR { RecordBar(set: s, type: type, unit: unit) }
    }

    // MARK: Sheets

    @ViewBuilder
    private func panelView(_ p: Panel, _ w: Workout) -> some View {
        switch p {
        case .more:
            SheetHeading(title: w.name.isEmpty ? "Workout" : w.name)
            VStack(spacing: 0) {
                SheetRow(title: "Edit workout", leads: true) { change("Can’t edit workout") { next = .edit; panel = nil } }
                SheetRow(title: "Repeat workout", leads: true) { next = .repeatIt; panel = nil }
                SheetRow(title: "Save as template", leads: true) { change("Can’t save template") { saveTemplate(w) } }
                SheetRow(title: "Delete workout…", destructive: true) { change("Can’t delete workout") { panel = .delete } }
            }
            BigButton(title: "Cancel", fill: .ink) { panel = nil }
        case .delete:
            DeleteWorkoutPanel(workout: w, busy: busy, delete: { delete(w) }) { panel = nil }
        case .deleteFailed:
            failure("Couldn’t delete workout", "\(w.name) is still here. Try again or keep it.", keep: "Keep workout") { delete(w) }
        case .saved(let name):
            SheetHeading(title: "Template saved", detail: "\(name) is in Train → Templates.").padding(.bottom, 4)
            BigButton(title: "Done") { panel = nil }
        case .readOnly(let title):
            SheetHeading(title: title, detail: store.readOnlyReason).padding(.bottom, 4)
            BigButton(title: "Back") { panel = nil }
        case .saveFailed:
            failure("Couldn’t save template", "The workout is unchanged. Try again.", keep: "Cancel") { saveTemplate(w) }
        }
    }

    @ViewBuilder
    private func failure(_ title: String, _ detail: String, keep: String, retry: @escaping () -> Void) -> some View {
        SheetHeading(title: title, detail: detail).padding(.bottom, 4)
        BigButton(title: "Retry", enabled: !busy, action: retry)
        BigButton(title: keep, fill: .ink, enabled: !busy) { panel = nil }
    }

    /// When nothing can be saved in this run the reason comes at once, instead of a Retry that never works.
    private func change(_ cant: String, _ action: () -> Void) {
        if store.readOnlyReason == nil { action() } else { panel = .readOnly(cant) }
    }

    private func saveTemplate(_ w: Workout) {
        guard !busy else { return }
        busy = true
        Task {
            let t = await store.addTemplate(from: w)
            busy = false
            panel = t.map { .saved($0.name) } ?? .saveFailed
        }
    }

    private func delete(_ w: Workout) {
        guard !busy else { return }
        busy = true
        gone = w
        Task {
            let ok = await store.removeWorkout(w.id)
            busy = false
            if ok {
                next = .deleted
                panel = nil
            } else {
                panel = .deleteFailed
            }
        }
    }

    /// A page or a question can only open once the sheet is out of the way.
    private func follow() {
        defer { next = nil }
        switch next {
        case .edit: editing = store.workout(workoutID)
        case .repeatIt: if let w = store.workout(workoutID) { store.repeatWorkout(w) }
        case .deleted:
            onDelete(gone.map { $0.name.isEmpty ? "Workout" : $0.name } ?? "Workout")
            dismiss()
        case nil: break
        }
    }
}

/// "Delete Upper Body?" with what goes (H11). Shared by the detail page and the editor.
struct DeleteWorkoutPanel: View {
    let workout: Workout
    let busy: Bool
    let delete: () -> Void
    let cancel: () -> Void

    var body: some View {
        let w = workout, n = w.doneSetCount
        let day = w.start.formatted(.dateTime.month(.abbreviated).day())
        SheetHeading(title: "Delete \(w.name.isEmpty ? "workout" : w.name)?",
                     detail: "The workout from \(day) at \(w.start.formatted(date: .omitted, time: .shortened)) and its \(n == 1 ? "set" : "\(n) sets") will be deleted.")
            .padding(.bottom, 4)
        BigButton(title: "Delete workout", fill: .destructive, enabled: !busy, action: delete)
        BigButton(title: "Cancel", fill: .ink, enabled: !busy, action: cancel)
    }
}

/// "1   135 lb × 5          135 × 5": 52 pt. Without an earlier time to set beside it, the reps move
/// to the right instead.
struct HistorySetRow: View {
    let number: Int
    let set: SetEntry
    let type: LogType
    let unit: WeightUnit
    let last: SetEntry?
    /// There is an earlier workout with this exercise.
    let comparable: Bool
    var rpe = true
    /// Tapping a value edits it; nil where sets are only read.
    var onField: ((FieldKind) -> Void)?

    var body: some View {
        let split = !comparable && onField == nil && type == .weightReps && (set.weightKg ?? 0) > 0 && set.reps != nil
        // With large text the right side goes under the values, or it would be cut to "1…".
        let large = ScreenFit.isLarge
        VStack(alignment: .leading, spacing: 0) {
            line(split, right: !large)
            if large { right(split).padding(.leading, 48).padding(.bottom, 10) }
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        // In the editor the space around the values opens the last one, as a bigger target.
        .contentShape(Rectangle())
        .onTapGesture { onField?(type.fields.last ?? .reps) }
        .accessibilityElement(children: onField == nil ? .combine : .contain)
    }

    private func right(_ split: Bool) -> some View {
        Text([rpe ? set.rpe.map { "RPE \(Fmt.number($0))" } : nil, trailing(split)].compactMap { $0 }.joined(separator: "  ·  "))
            .font(.text(14).monospacedDigit())
            .foregroundStyle(Color.tallyMuted)
            .lineLimit(ScreenFit.isLarge ? 2 : 1)
            .minimumScaleFactor(0.8)
            .padding(.trailing, 8)
            .accessibilityLabel(comparable ? "Last time \(trailing(false) ?? "none")" : trailing(split) ?? "")
    }

    private func line(_ split: Bool, right showsRight: Bool) -> some View {
        HStack(spacing: 0) {
            Text("\(number)")
                .font(.bounded(17, .bold).monospacedDigit())
                .lineLimit(1)
                .foregroundStyle(Color.tallyMuted)
                .frame(width: 44)
                .padding(.trailing, 4)
            Group {
                if let onField {
                    HStack(spacing: 0) {
                        ForEach(Array(SetPart.parts(set, type, unit).enumerated()), id: \.offset) { _, p in
                            if let f = p.field {
                                Button { onField(f) } label: {
                                    Text(p.text).frame(minHeight: 52).contentShape(Rectangle())
                                }
                                .buttonStyle(RowPressStyle())
                                .accessibilityLabel("Edit \(p.text), set \(number)")
                            } else {
                                Text(p.text).accessibilityHidden(true)
                            }
                        }
                    }
                } else {
                    Text(split ? SetPart.parts(set, type, unit)[0].text : Lift.text(set, type, unit))
                }
            }
            .font(.strong(18).monospacedDigit())
            .foregroundStyle(Color.tallyInk)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .layoutPriority(1)
            Spacer(minLength: 8)
            if showsRight { right(split) }
        }
        .frame(minHeight: 52)
    }

    private func trailing(_ split: Bool) -> String? {
        if split { return set.reps.map { $0 == 1 ? "1 rep" : "\($0) reps" } }
        guard comparable else { return nil }
        return last.map { Lift.text($0, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ") } ?? "—"
    }
}

/// "PR          RPE 8 · Est. 162 lb", under the set that set the record.
private struct RecordBar: View {
    let set: SetEntry
    let type: LogType
    let unit: WeightUnit

    var body: some View {
        let max = RecordIndex.loaded(type) ? RecordIndex.e1RM(set) : nil
        HStack(spacing: 8) {
            Text("PR").font(.text(14.5, .regular)).foregroundStyle(Color.tallyInk)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Color.tallyPeach, in: Capsule())
                .accessibilityLabel("Personal record")
            Spacer(minLength: 0)
            Text([set.rpe.map { "RPE \(Fmt.number($0))" }, max.map { "Est. \(Fmt.grouped(unit.fromKg($0))) \(unit.rawValue)" }]
                .compactMap { $0 }.joined(separator: " · "))
                .font(.text(17, .regular).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(Color.tallySoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Which sets are in sight

/// Where the rows of long exercises are. Only the label reads the ranges, so scrolling redraws a
/// line of text and not the workout.
@Observable @MainActor
final class VisibleSets {
    private(set) var ranges: [UUID: ClosedRange<Int>] = [:]
    @ObservationIgnored var bottom: CGFloat = 0
    @ObservationIgnored private var tops: [UUID: CGFloat] = [:]
    @ObservationIgnored private var frames: [UUID: [Int: ClosedRange<CGFloat>]] = [:]

    func setTop(_ y: CGFloat, _ id: UUID) { tops[id] = y; update(id) }

    func set(_ frame: ClosedRange<CGFloat>?, _ i: Int, _ id: UUID) { frames[id, default: [:]][i] = frame; update(id) }

    /// Set numbers, from 1, that are whole between the heading and the bottom edge.
    private func update(_ id: UUID) {
        guard let top = tops[id] else { return }
        let r = Self.whole(frames[id] ?? [:], top: top, bottom: bottom)
        if ranges[id] != r { ranges[id] = r }
    }

    nonisolated static func whole(_ frames: [Int: ClosedRange<CGFloat>], top: CGFloat, bottom: CGFloat) -> ClosedRange<Int>? {
        let seen = frames.filter { $0.value.lowerBound >= top - 1 && $0.value.upperBound <= bottom + 1 }.keys
        guard let a = seen.min(), let b = seen.max() else { return nil }
        return (a + 1)...(b + 1)
    }
}

private struct TrackedRow: ViewModifier {
    let on: Bool
    let exercise: UUID
    let index: Int
    let rows: VisibleSets

    func body(content: Content) -> some View {
        if on {
            content
                .onGeometryChange(for: ClosedRange<CGFloat>.self) { p in
                    let f = p.frame(in: .global)
                    return f.minY...max(f.minY, f.maxY)
                } action: { rows.set($0, index, exercise) }
                .onDisappear { rows.set(nil, index, exercise) }
        } else {
            content
        }
    }
}

/// "20 sets", and "Sets 10–20 of 20" once the first ones have scrolled away.
private struct SetRangeLabel: View {
    let exercise: UUID
    let count: Int
    let rows: VisibleSets

    var body: some View {
        let r = rows.ranges[exercise]
        Text(r.map { $0.lowerBound > 1 ? "Sets \($0.lowerBound)–\($0.upperBound) of \(count)" : "\(count) sets" } ?? "\(count) sets")
            .font(.text(14).monospacedDigit())
            .foregroundStyle(Color.tallyMuted)
    }
}
