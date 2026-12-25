import SwiftUI

// Rows of the live workout list (WorkoutView, issue #28): the exercise header, one plain row per
// set, the "+ Add set" row, the rest bar and the undo toast. Rows are flat and
// take plain values, so a change to one set redraws that row and not the whole list.

/// History facts per exercise name, computed once and reused on every redraw. The ruler changes
/// `Store.active` many times a second, and `lastSets` sorts the whole history.
@MainActor
final class LiveHistoryCache {
    struct Entry {
        var last: [SetEntry]
        /// The exercise's records before this workout (nil without history: no records then).
        var prior: RecordIndex.ExerciseRecords?
        var type: LogType

        /// Best earlier set by `Lift.score`, for the set card.
        var best: (score: Double, set: SetEntry)? { prior?.best.map { ($0.value, $0.set) } }
    }

    private var entries: [String: Entry] = [:]
    private var key = ""

    func entry(_ name: String, store: Store) -> Entry {
        // Keyed by the history version, not the count: editing a past workout keeps the count (#53).
        let k = "\(store.historyVersion)|\(store.settings.lastTime)|\(store.active?.name ?? "")"
        if k != key { entries = [:]; key = k }
        let id = name.lowercased()
        if let e = entries[id] { return e }
        let e = Entry(last: store.lastSets(for: name), prior: store.records.records(store.exerciseKey(name)),
                      type: store.logType(name))
        entries[id] = e
        return e
    }

    /// Placeholder values for set `index` (same rule as `Store.suggestion`, from cached history).
    static func suggestion(_ ex: ExerciseEntry, index: Int, last: [SetEntry]) -> SetEntry {
        var out = SetEntry()
        if index < last.count {
            let l = last[index]
            out.weightKg = l.weightKg; out.reps = l.reps; out.seconds = l.seconds; out.distanceM = l.distanceM
        }
        if index > 0, index - 1 < ex.sets.count {
            let above = ex.sets[index - 1]
            if out.weightKg == nil { out.weightKg = above.weightKg }
            if out.reps == nil { out.reps = above.reps }
            if out.seconds == nil { out.seconds = above.seconds }
            if out.distanceM == nil { out.distanceM = above.distanceM }
        }
        return out
    }

    /// The set logged so far that holds this workout's record for the exercise (at most one),
    /// with the set it beat. Same rule as the Summary and History (`RecordIndex.evaluate`).
    static func records(_ ex: ExerciseEntry, prior: RecordIndex.ExerciseRecords?, type: LogType)
        -> (ids: Set<UUID>, beaten: [UUID: SetEntry]) {
        guard let e = RecordIndex.evaluate(ex.sets, type: type, prior: prior) else { return ([], [:]) }
        return ([e.set.id], [e.set.id: e.previous.set])
    }
}

struct SetRef: Codable, Equatable, Identifiable {
    var exID: UUID
    var setID: UUID
    var id: UUID { setID }
}

// MARK: Large text

extension Font {
    /// For text in a place that can't grow with it (a bar along the top, a day of the calendar).
    static func bounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size * min(ScreenFit.shared.factor, 1.4), weight: weight)
    }
}

/// Two things side by side; with large text the second goes under the first.
struct PairStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 8
    @ViewBuilder let content: () -> Content

    var body: some View {
        let layout = ScreenFit.isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content() }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Exercise header

struct ExerciseHeaderModel: Equatable {
    var name: String
    var note: String
}

/// The blue barbell on its lavender disc, beside an exercise or a template.
struct BarbellDisc: View {
    var size: CGFloat = 34

    var body: some View {
        BarbellIcon()
            .stroke(Color.tallyAccent, style: StrokeStyle(lineWidth: 2.2 * (size - 10) / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size - 10, height: size - 10)
            .frame(width: size, height: size)
            .background(Color.tallySoft, in: Circle())
            .accessibilityHidden(true)
    }
}

/// "M3 9v6 m3-9v12 m12-12v12 m3-9v6 M6 12h12" on a 24 pt canvas.
struct BarbellIcon: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.width / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
        return Path { p in
            for (x, y0, y1) in [(3.0, 9.0, 15.0), (6, 6, 18), (18, 6, 18), (21, 9, 15)] {
                p.move(to: pt(x, y0))
                p.addLine(to: pt(x, y1))
            }
            p.move(to: pt(6, 12))
            p.addLine(to: pt(18, 12))
        }
    }
}

/// The blue "•••" of a menu, in the middle of its 44 pt target.
struct MoreDots: View {
    var body: some View {
        Text("•••")
            .font(.system(size: 17, weight: .bold))
            .tracking(2)
            .foregroundStyle(Color.tallyAccent)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// The barbell, the name (up to two lines), its note, the menu; "Last time" over the right column.
struct ExerciseHeaderRow: View, Equatable {
    let m: ExerciseHeaderModel
    let onMenu: () -> Void

    static func == (a: Self, b: Self) -> Bool { a.m == b.m }

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack(alignment: .center, spacing: 11) {
                BarbellDisc()
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.name)
                        .font(.display(21, .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if !m.note.isEmpty {
                        Text(m.note).font(.text(14)).foregroundStyle(Color.tallyMuted).lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                Button(action: onMenu) { MoreDots() }
                    .buttonStyle(RowPressStyle())
                    .accessibilityLabel("\(m.name) options")
                    .frame(height: 34)
            }
            .frame(minHeight: 34)
            Text("Last time")
                .font(.text(14))
                .foregroundStyle(Color.tallyMuted)
                .frame(minHeight: 19)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .padding(.trailing, 8)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: Set row

/// One piece of a set as its row shows it: a value you can tap, or the text between two.
struct SetPart: Equatable {
    var text: String
    var field: FieldKind?

    /// "135 lb" "×" "5": the values of a set in order, each with its unit.
    static func parts(_ s: SetEntry, _ type: LogType, _ unit: WeightUnit) -> [SetPart] {
        let reps = s.reps.map(String.init) ?? "—"
        let clock = SetPart(text: s.seconds.map(Fmt.time) ?? "—", field: .seconds)
        switch type {
        case .weightReps, .weightedBodyweight, .assistedBodyweight:
            let sign = type == .weightedBodyweight ? "+" : ""
            let assist = type == .assistedBodyweight ? " assist" : ""
            let kg = s.weightKg.map { "\($0 > 0 ? sign : "")\(Fmt.amount(unit.fromKg($0)))" } ?? "—"
            return [SetPart(text: "\(kg) \(unit.rawValue)\(assist)", field: .weight),
                    SetPart(text: " × "), SetPart(text: reps, field: .reps)]
        case .reps: return [SetPart(text: "\(reps) reps", field: .reps)]
        case .duration: return [clock]
        case .distanceDuration:
            let d = s.distanceM.map { Fmt.amount(unit.fromMetres($0), places: 3) } ?? "—"
            return [SetPart(text: "\(d) \(unit.distanceLabel)", field: .distance), SetPart(text: " · "), clock]
        }
    }
}

struct SetRowModel: Equatable {
    var parts: [SetPart]
    var last: String
    var done: Bool
    /// The next set to do: apricot with a border.
    var current: Bool
    var pr: Bool
    var rpe: Double?
    var a11y: String
}

/// "✓  135 lb × 5        135 × 5": 52 pt. The circle logs, a number opens the editor on that field.
struct SetRow: View, Equatable {
    let m: SetRowModel
    let onCircle: () -> Void
    let onField: (FieldKind) -> Void

    static func == (a: Self, b: Self) -> Bool { a.m == b.m }

    var body: some View {
        // With large text the values have the line to themselves; the rest goes under them.
        let large = ScreenFit.isLarge
        VStack(alignment: .leading, spacing: 0) {
            line(large: large)
            if large {
                VStack(alignment: .leading, spacing: 4) {
                    if m.pr || m.rpe != nil { HStack(spacing: 0) { marks } }
                    lastTime
                }
                .padding(.leading, 48)
                .padding(.bottom, 10)
            }
        }
        .buttonStyle(RowPressStyle())
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background {
            if m.current {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                shape.fill(Color.tallyPeach).overlay { shape.strokeBorder(Color.tallyPeachBorder, lineWidth: 1) }
            }
        }
    }

    private var lastTime: some View {
        Text(m.last)
            .font(.text(14).monospacedDigit())
            .foregroundStyle(Color.tallyMuted)
            .lineLimit(ScreenFit.isLarge ? 2 : 1)
            .padding(.trailing, 8)
            .accessibilityLabel("Last time \(m.last)")
    }

    private func line(large: Bool) -> some View {
        HStack(spacing: 0) {
            Button(action: onCircle) {
                circle.frame(width: 44, height: 52).contentShape(Rectangle())
            }
            .accessibilityLabel(m.a11y)
            .accessibilityHint(m.done ? "Opens it to correct" : "Logs this set")
            HStack(spacing: 0) {
                ForEach(Array(m.parts.enumerated()), id: \.offset) { i, p in
                    if let f = p.field {
                        Button { onField(f) } label: {
                            Text(p.text).frame(minWidth: i == 0 ? 0 : 44, minHeight: 52, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Edit \(p.text)")
                    } else {
                        Text(p.text).accessibilityHidden(true)
                    }
                }
            }
            .font(.strong(18).monospacedDigit())
            .foregroundStyle(Color.tallyInk)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.leading, 4)
            .layoutPriority(1)
            Spacer(minLength: 8)
            if !large {
                marks
                lastTime
            }
        }
    }

    @ViewBuilder
    private var marks: some View {
        if let r = m.rpe {
            Text("RPE \(Fmt.number(r))").font(.text(12).monospacedDigit()).foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .padding(.trailing, 8)
        }
        if m.pr {
            PeachTag(text: "PR")
                .fixedSize()
                .padding(.trailing, 8)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var circle: some View {
        if m.done {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.tallyOnKnob)
                .frame(width: 24, height: 24)
                .background(Color.tallyFill, in: Circle())
        } else {
            Circle().fill(.clear)
                .overlay { Circle().strokeBorder(m.current ? Color.tallyPeachRing : Color.tallyTodoRing, lineWidth: 2) }
                .frame(width: 24, height: 24)
        }
    }
}

/// A set passed over (M12): out of the way, one tap from coming back.
struct SkippedSetRow: View {
    let number: Int
    let onRestore: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set \(number)").font(.strong(17)).foregroundStyle(Color.tallyInk)
                Text("Skipped").font(.text(14)).foregroundStyle(Color.tallyMuted)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button(action: onRestore) {
                Text("Restore").font(.strong(16)).foregroundStyle(Color.tallyAccent)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .accessibilityLabel("Restore set \(number)")
        }
        .frame(minHeight: 69)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

/// "+ Add set" under an exercise's sets.
struct AddSetRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("+ Add set")
                .font(.strong(17))
                .foregroundStyle(Color.tallyAccent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }
}

/// Flat rows dim a little while held (no metal to sink).
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

// MARK: Rest bar

/// "Rest 01:18   +30 s   Skip". The time opens the rest controls; a paused rest offers Resume.
struct RestBar: View {
    @Environment(Store.self) private var store
    @State private var showControls = false

    var body: some View {
        Group {
            if ScreenFit.shared.factor > 1.4 {
                // Accessibility sizes: the time has a line of its own.
                VStack(alignment: .leading, spacing: 0) {
                    time
                    HStack(spacing: 8) { more; Spacer(minLength: 0); skip }
                }
            } else {
                HStack(spacing: 0) { time; Spacer(minLength: 0); more; Spacer(minLength: 0); skip }
            }
        }
        .buttonStyle(RowPressStyle())
        .foregroundStyle(Color.tallyAccent)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .background(Color.tallySoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .sheet(isPresented: $showControls) { RestSheet() }
    }

    private var time: some View {
        let rest = store.rest
        let layout = ScreenFit.shared.factor > 1.4 ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return Button { showControls = true } label: {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let left = Int(rest.remaining(at: ctx.date).rounded(.up))
                layout {
                    Text(rest.isPaused ? "Paused" : "Rest").font(.text(14)).foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                        .frame(minHeight: 18)
                    Text(RestSheet.clock(left))
                        .font(.display(23, .black).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(minHeight: 27)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(rest.isPaused ? "Rest paused" : "Rest"), \(Fmt.clock(Double(left))) left")
            }
        }
        .accessibilityHint("Opens the rest controls")
    }

    private var more: some View {
        let rest = store.rest
        return Button { if rest.isPaused { rest.togglePause() } else { rest.adjust(by: 30) } } label: {
            Text(rest.isPaused ? "Resume" : "+30 s").font(.strong(17)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(rest.isPaused ? "Resume rest" : "Add 30 seconds")
    }

    private var skip: some View {
        Button { store.rest.skip() } label: {
            Text("Skip").font(.strong(17)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Skip rest")
    }
}

/// The rest up close (design W12, E11): 15 seconds either way, pause, back to the start, skip.
/// It leaves by itself when the rest ends.
struct RestSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    static func clock(_ s: Int) -> String { String(format: "%02d:%02d", s / 60, s % 60) }

    var body: some View {
        let rest = store.rest
        let less = step("−15 s", label: "15 seconds less") { rest.adjust(by: -15) }
        let pause = step(rest.isPaused ? "Resume" : "Pause", label: rest.isPaused ? "Resume rest" : "Pause rest") { rest.togglePause() }
        let more = step("+15 s", label: "15 seconds more") { rest.adjust(by: 15) }
        VStack(alignment: .leading, spacing: 0) {
            SheetBar(title: rest.isPaused ? "Rest paused" : "Rest", cancel: nil, done: "Done") { dismiss() }
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let left = Int(rest.remaining(at: ctx.date).rounded(.up))
                Text(Self.clock(left))
                    .font(.display(33, .bold).monospacedDigit())
                    .tracking(-1.32)
                    .foregroundStyle(Color.tallyInk)
                    .frame(minHeight: 41)
                    .accessibilityLabel("\(Fmt.clock(Double(left))) left")
            }
            .padding(.top, 16)
            Group {
                if ScreenFit.shared.factor > 1.4 {
                    VStack(alignment: .leading, spacing: 0) {
                        pause
                        HStack(spacing: 8) { less; Spacer(minLength: 0); more }
                    }
                } else {
                    HStack(spacing: 0) { less; Spacer(minLength: 0); pause; Spacer(minLength: 0); more }
                }
            }
            .padding(.top, 2)
            VStack(spacing: 10) {
                BigButton(title: "Reset to \(Fmt.clock(rest.initial))", fill: .ink) { rest.reset() }
                BigButton(title: "Skip rest") { rest.skip() }
            }
            .padding(.top, 10)
        }
        .fittedSheet()
        .onChange(of: rest.isActive) { _, on in if !on { dismiss() } }
    }

    private func step(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.strong(17))
                .foregroundStyle(Color.tallyAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(label)
    }
}

// MARK: Undo

struct UndoItem: Equatable {
    let id = UUID()
    let message: String
    /// The exercise as it was before the change.
    let exercise: ExerciseEntry
    /// Where it was, when the whole exercise went.
    let index: Int?
    /// The set that went, and where it was, when only one set went. Undo puts back just that set,
    /// so sets logged in the meantime stay (docs/data-rules.md, rule 9).
    var removedSet: SetEntry? = nil
    var setIndex: Int? = nil
    /// The logged set that was marked incomplete, as it was.
    var reopened: SetEntry? = nil
    /// The rest that stopped with it.
    var rest: RestTimer.Saved? = nil
}

/// "Removed Squat · Undo", for five seconds above the bar.
struct UndoToast: View {
    let item: UndoItem
    let undo: () -> Void

    var body: some View { UndoBar(message: item.message, undo: undo) }
}

struct UndoBar: View {
    let message: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message)
                .font(.text(17))
                .foregroundStyle(Color.tallyInk)
                .lineLimit(ScreenFit.isLarge ? 3 : 1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button(action: undo) {
                Text("Undo")
                    .font(.strong(17))
                    .foregroundStyle(Color.tallyAccent)
                    .fixedSize()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .background(Color.tallySoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

extension Store {
    /// Takes the check off a logged set and keeps its values (R06). Only its own rest stops.
    func markIncomplete(_ exID: UUID, _ setID: UUID) {
        rest.stopIfAnchored(setID)
        updateSet(exID, setID) { $0.done = false }
    }

    /// Passes over a set still to do, or brings it back. Never touches a logged one.
    func setSkipped(_ exID: UUID, _ setID: UUID, _ on: Bool) {
        updateSet(exID, setID) { s in
            guard !s.done else { return }
            s.skipped = on ? true : nil
        }
    }

    /// Undoes `markIncomplete`: logged again at its first time, with the values it has now.
    func markLogged(_ exID: UUID, again was: SetEntry) {
        let type = logType(ex: exID)
        updateSet(exID, was.id) { s in
            guard !s.done, Lift.isLoggable(s, type) else { return }
            s.done = true
            s.loggedAt = was.loggedAt
        }
    }

    /// Removes one set (swipe on its row). Stops the rest if it points at it.
    func removeSet(_ exID: UUID, _ setID: UUID) {
        rest.stopIfAnchored(setID)
        updateExercise(exID) { $0.sets.removeAll { $0.id == setID } }
    }

    /// Puts back an exercise as it was (undo): in place if it is still there, else at `index`.
    func restoreExercise(_ e: ExerciseEntry, at index: Int?) {
        guard active != nil else { return }
        if let i = active!.exercises.firstIndex(where: { $0.id == e.id }) {
            active!.exercises[i] = e
        } else {
            active!.exercises.insert(e, at: min(index ?? active!.exercises.count, active!.exercises.count))
        }
    }

    /// Puts back one removed set (undo) at `index` in its exercise, leaving every other set as it
    /// is now. If the exercise itself is gone, it comes back as it was when the set was removed.
    func restoreSet(_ set: SetEntry, at index: Int, in snapshot: ExerciseEntry) {
        guard active != nil else { return }
        guard let i = active!.exercises.firstIndex(where: { $0.id == snapshot.id }) else {
            restoreExercise(snapshot, at: nil)
            return
        }
        guard !active!.exercises[i].sets.contains(where: { $0.id == set.id }) else { return }
        active!.exercises[i].sets.insert(set, at: min(max(0, index), active!.exercises[i].sets.count))
    }

    /// Moves the exercise one place later.
    func moveDown(_ exID: UUID) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == exID }),
              i + 1 < active!.exercises.count else { return }
        active!.exercises.swapAt(i, i + 1)
    }
}
