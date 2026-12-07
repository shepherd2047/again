import SwiftUI

// Rows of the live workout list (WorkoutView, issue #28): the exercise header, one plain row per
// set, the "+ Add set" row, the rest banner and the undo toast. Rows are flat (no metal, #38) and
// take plain values, so a change to one set redraws that row and not the whole list.

/// History facts per exercise name, computed once and reused on every redraw. The ruler changes
/// `Store.active` many times a second, and `lastSets` / `sessions` sort the whole history.
@MainActor
final class LiveHistoryCache {
    struct Entry {
        var last: [SetEntry]
        /// Best earlier set by `Lift.score` (nil without history: no records then).
        var best: (score: Double, set: SetEntry)?
    }

    private var entries: [String: Entry] = [:]
    private var key = ""

    func entry(_ name: String, store: Store) -> Entry {
        let k = "\(store.finished.count)|\(store.settings.lastTime)|\(store.active?.name ?? "")"
        if k != key { entries = [:]; key = k }
        let id = name.lowercased()
        if let e = entries[id] { return e }
        let type = store.logType(name)
        var best: (score: Double, set: SetEntry)?
        for session in store.sessions(name) {
            for s in session.sets {
                if let v = Lift.score(s, type), v > (best?.score ?? -Double.infinity) { best = (v, s) }
            }
        }
        let e = Entry(last: store.lastSets(for: name), best: best)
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

    /// Sets logged today that beat every earlier set (history first, then earlier sets today),
    /// with the set each one beat.
    static func records(_ ex: ExerciseEntry, best: (score: Double, set: SetEntry)?, type: LogType)
        -> (ids: Set<UUID>, beaten: [UUID: SetEntry]) {
        guard var b = best else { return ([], [:]) }
        var ids = Set<UUID>()
        var beaten: [UUID: SetEntry] = [:]
        for s in ex.sets where s.done {
            guard let v = Lift.score(s, type), v > b.score + 0.0001 else { continue }
            ids.insert(s.id)
            beaten[s.id] = b.set
            b = (v, s)
        }
        return (ids, beaten)
    }
}

struct SetRef: Equatable {
    var exID: UUID
    var setID: UUID
}

// MARK: Exercise header

enum ExerciseAction { case addSet, removeLastSet, moveUp, moveDown, reorder, note, remove }

struct ExerciseHeaderModel: Equatable {
    var name: String
    var note: String
    var done: Int
    var total: Int
    var current: Bool
    var next: Bool
    var first: Bool
    var last: Bool
    var canReorder: Bool
}

/// "● Squat            NEXT  2/5  ⋯": name up to two lines, the note under it, the menu.
struct ExerciseHeaderRow: View, Equatable {
    let m: ExerciseHeaderModel
    let action: (ExerciseAction) -> Void

    static func == (a: Self, b: Self) -> Bool { a.m == b.m }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if m.current {
                        Circle().fill(Color.tallyAccent).frame(width: 8, height: 8)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    }
                    Text(m.name)
                        .font(.display(20, .bold))
                        .tracking(-0.4)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(2)
                }
                if !m.note.isEmpty {
                    Text(m.note)
                        .font(.text(13))
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            if m.next { NextTag() }
            Text(m.total > 0 && m.done == m.total ? "Done" : "\(m.done)/\(m.total)")
                .font(.text(15, .semibold).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .fixedSize()
            Menu {
                Button { action(.addSet) } label: { Label("Add a set", systemImage: "plus") }
                Button { action(.removeLastSet) } label: { Label("Remove last set", systemImage: "minus") }
                    .disabled(m.total == 0)
                Button { action(.note) } label: {
                    Label(m.note.isEmpty ? "Add note" : "Edit note", systemImage: "text.alignleft")
                }
                Divider()
                Button { action(.moveUp) } label: { Label("Move up", systemImage: "arrow.up") }
                    .disabled(m.first)
                Button { action(.moveDown) } label: { Label("Move down", systemImage: "arrow.down") }
                    .disabled(m.last)
                Button { action(.reorder) } label: { Label("Reorder exercises…", systemImage: "arrow.up.arrow.down") }
                    .disabled(!m.canReorder)
                Divider()
                Button(role: .destructive) { action(.remove) } label: { Label("Remove exercise", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("\(m.name) options")
        }
        .padding(.leading, 4)
        .padding(.top, m.first ? 4 : 20)
        .padding(.bottom, 2)
        .accessibilityElement(children: .contain)
    }
}

// MARK: Set row

struct SetRowModel: Equatable {
    var index: Int
    var text: String
    var done: Bool
    var pr: Bool
    /// The set to do next while the card is folded away (rest): an accent ring.
    var upNext: Bool
    var a11y: String
}

/// "2   110 × 5              PR ✓": 44 pt, flat. Logged sets sit on a faint fill in ink;
/// sets still to do are outlined, their values (last time's) muted. Tap to make it current.
struct SetRow: View, Equatable {
    let m: SetRowModel
    let onTap: () -> Void

    static func == (a: Self, b: Self) -> Bool { a.m == b.m }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text("\(m.index + 1)")
                    .font(.text(15, .semibold).monospacedDigit())
                    .foregroundStyle(m.upNext ? Color.tallyAccent : Color.tallyMuted)
                    .frame(width: 22, alignment: .leading)
                Text(m.text)
                    .font(.text(17, m.done ? .semibold : .medium).monospacedDigit())
                    .foregroundStyle(m.done || m.upNext ? Color.tallyInk : Color.tallyMuted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if m.pr {
                    Text("PR").font(.text(12, .bold)).foregroundStyle(Color.tallyAccent)
                }
                status
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(m.done ? Color.tallyHairline : Color.clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(m.a11y)
        .accessibilityHint(m.done ? "Edit this set" : "Make this the current set")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var status: some View {
        if m.done {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.tallyMuted)
                .frame(width: 20)
        } else {
            Circle()
                .strokeBorder(m.upNext ? Color.tallyAccent : Color.tallyTickMinor, lineWidth: m.upNext ? 2 : 1.5)
                .frame(width: 18, height: 18)
                .frame(width: 20)
        }
    }
}

/// "+ Add set" under an exercise's sets.
struct AddSetRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                Text("Add set").font(.text(14, .semibold))
                Spacer()
            }
            .foregroundStyle(Color.tallyMuted)
            .padding(.horizontal, 14)
            .frame(height: 40)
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

// MARK: Rest banner

/// Rest as one band under the header: "REST 1:12 of 1:30 · Next Squat set 3 · 110 × 5",
/// −15 / pause / +15, and a thin line that runs down. The list stays in view for planning.
struct RestBanner: View {
    @Environment(Store.self) private var store
    /// "Next" / "Squat" / "Set 3 · 110 × 5", or after a record
    /// "New best · 95 × 8" / "beats 92.5 × 8" / "Next: Squat, set 3".
    let label: String
    let nextTitle: String
    let nextDetail: String
    let newBest: Bool

    var body: some View {
        let rest = store.rest
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                    let remaining = rest.remaining(at: ctx.date)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            CapLabel(text: rest.isPaused ? "Paused" : "Rest", color: .tallyAccent)
                            Text("of \(Fmt.clock(rest.total))")
                                .font(.text(12).monospacedDigit())
                                .foregroundStyle(Color.tallyMuted)
                        }
                        Text(Fmt.clock(remaining))
                            .font(.display(34, .bold).monospacedDigit())
                            .tracking(-1.4)
                            .foregroundStyle(Dial.heroFill)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rest, \(Fmt.clock(remaining)) left of \(Fmt.clock(rest.total))")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.text(12, .semibold))
                        .foregroundStyle(newBest ? Color.tallyAccent : Color.tallyMuted)
                    Text(nextTitle)
                        .font(.text(14, .semibold))
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(1)
                    Text(nextDetail)
                        .font(.text(13).monospacedDigit())
                        .foregroundStyle(Color.tallyMuted)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    small("gobackward.15", "Minus 15 seconds") { rest.adjust(by: -15) }
                    small(rest.isPaused ? "play.fill" : "pause.fill", rest.isPaused ? "Resume rest" : "Pause rest") { rest.togglePause() }
                    small("goforward.15", "Plus 15 seconds") { rest.adjust(by: 15) }
                }
            }
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.tallyTickMinor)
                        Capsule().fill(Color.tallyAccent)
                            .frame(width: g.size.width * rest.progress(at: ctx.date))
                            .animation(.linear(duration: 0.25), value: rest.progress(at: ctx.date))
                    }
                }
                .frame(height: 3)
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func small(_ symbol: String, _ a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.tallyInk)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(a11y)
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
}

/// "Removed Squat · Undo", for five seconds above the bar.
struct UndoToast: View {
    let item: UndoItem
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(item.message)
                .font(.text(15, .semibold))
                .foregroundStyle(Color.tallyInk)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: undo) {
                Text("Undo")
                    .font(.text(15, .bold))
                    .foregroundStyle(Color.tallyAccent)
                    .frame(height: 44)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(height: 52)
        .raised(Capsule())
    }
}

extension Store {
    /// Removes one set (swipe on its row). Closes the pad and stops the rest if they point at it.
    func removeSet(_ exID: UUID, _ setID: UUID) {
        if pad.focus?.setID == setID { padDone() }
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
