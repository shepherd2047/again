import SwiftUI

/// What the bottom sheet over the live workout shows (design M01-M12, R05). One sheet that turns its
/// pages, so going from "Manage sets" to a set never closes one sheet to open another.
enum WorkoutPanel: Equatable {
    case workout, rename, reorder
    case exercise(UUID), note(UUID), sets(UUID), removeExercise(UUID)
    case set(SetRef), rpe(SetRef), deleteSet(SetRef)
}

/// What the workout screen does once the sheet has gone.
enum PanelResult {
    case editSet(SetRef), reopen(SetRef), deleteSet(SetRef), removeExercise(UUID), discard, addedSet
}

struct WorkoutPanelSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var page: WorkoutPanel
    /// A set as its row shows it, "95 lb × 8".
    let value: (SetRef) -> String
    /// The set to do next.
    let next: UUID?
    let onResult: (PanelResult) -> Void

    @State private var text = ""
    @FocusState private var typing: Bool
    private static let rpeValues: [Double] = Array(stride(from: 10.0, through: 6.0, by: -0.5))

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch page {
            case .workout: workoutMenu
            case .rename:
                form("Rename", label: "Workout name", canSave: !trimmed.isEmpty) { store.active?.name = trimmed }
                    .onAppear { text = store.active?.name ?? "" }
            case .reorder: reorder
            case .exercise(let id): if let ex = store.exercise(id) { exerciseMenu(ex) }
            case .note(let id):
                if let ex = store.exercise(id) {
                    form("Note", label: ex.name, canSave: true) { store.updateExercise(id) { $0.note = trimmed } }
                        .onAppear { text = ex.note }
                    Text("Saved with this workout.").font(.text(14)).foregroundStyle(Color.tallyMuted).padding(.top, 6)
                }
            case .sets(let id): if let ex = store.exercise(id) { manageSets(ex) }
            case .removeExercise(let id): if let ex = store.exercise(id) { removeExercise(ex) }
            case .set(let r): withSet(r) { setMenu(r, $0, $1, $2) }
            case .rpe(let r): withSet(r) { rpe(r, $0, $1, $2) }
            case .deleteSet(let r): withSet(r) { ex, i, _ in
                question("Delete set \(i + 1)?", "\(value(r)) will be removed from \(ex.name).", yes: "Delete set") { end(.deleteSet(r)) }
            }
            }
        }
        .fittedSheet()
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func end(_ r: PanelResult) {
        onResult(r)
        dismiss()
    }

    @ViewBuilder
    private func withSet<V: View>(_ r: SetRef, @ViewBuilder _ view: (ExerciseEntry, Int, SetEntry) -> V) -> some View {
        if let ex = store.exercise(r.exID), let i = ex.sets.firstIndex(where: { $0.id == r.setID }) {
            view(ex, i, ex.sets[i])
        }
    }

    // MARK: Menus

    @ViewBuilder
    private var workoutMenu: some View {
        SheetHeading(title: store.active?.name ?? "")
        SheetRow(title: "Rename workout", leads: true) { page = .rename }
        if (store.active?.exercises.count ?? 0) > 1 {
            SheetRow(title: "Reorder exercises", leads: true) { page = .reorder }
        }
        SheetRow(title: "Discard workout…", destructive: true) { end(.discard) }
        cancel
    }

    @ViewBuilder
    private func exerciseMenu(_ ex: ExerciseEntry) -> some View {
        SheetHeading(title: ex.name)
        SheetRow(title: "Add set", leads: true) { store.addSet(ex.id); end(.addedSet) }
        SheetRow(title: "Exercise note", leads: true) { page = .note(ex.id) }
        if !ex.sets.isEmpty { SheetRow(title: "Manage sets", leads: true) { page = .sets(ex.id) } }
        SheetRow(title: "Remove exercise…", destructive: true) { page = .removeExercise(ex.id) }
        cancel
    }

    @ViewBuilder
    private func setMenu(_ r: SetRef, _ ex: ExerciseEntry, _ i: Int, _ s: SetEntry) -> some View {
        SheetHeading(title: "\(ex.name) · Set \(i + 1)")
        if s.done || s.skipped == true { small("\(value(r)) · \(s.done ? "Logged" : "Skipped")") }
        SheetRow(title: "Edit values", leads: true) { end(.editSet(r)) }
        SheetRow(title: s.rpe.map { "RPE \(Fmt.number($0))" } ?? "RPE", leads: true) { page = .rpe(r) }
        if s.done {
            SheetRow(title: "Mark incomplete") { end(.reopen(r)) }
        } else {
            SheetRow(title: s.skipped == true ? "Restore set" : "Skip set", leads: s.skipped != true) {
                store.setSkipped(r.exID, r.setID, s.skipped != true)
                dismiss()
            }
        }
        SheetRow(title: "Delete set…", destructive: true) { page = .deleteSet(r) }
        cancel
    }

    @ViewBuilder
    private func manageSets(_ ex: ExerciseEntry) -> some View {
        SheetHeading(title: ex.name)
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                    let r = SetRef(exID: ex.id, setID: s.id)
                    let state = s.done ? "Logged" : s.skipped == true ? "Skipped" : s.id == next ? "Up next" : nil
                    Button { page = .set(r) } label: {
                        twoLines("Set \(i + 1)", [value(r), state].compactMap { $0 }.joined(separator: " · ")) { MoreDots() }
                    }
                    .buttonStyle(RowPressStyle())
                    .accessibilityHint("Edit, RPE, skip or delete")
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(CGFloat(ex.sets.count) * 69 * max(1, ScreenFit.shared.factor), 480))
        .padding(.top, 10)
        BigButton(title: "Done", fill: .ink) { dismiss() }.padding(.top, 10)
    }

    @ViewBuilder
    private func rpe(_ r: SetRef, _ ex: ExerciseEntry, _ i: Int, _ s: SetEntry) -> some View {
        SheetHeading(title: "Rate of perceived exertion")
        small("\(ex.name) · Set \(i + 1)")
        ForEach(Self.rpeValues, id: \.self) { v in
            SheetRow(title: "RPE \(Fmt.number(v))", checked: s.rpe == v) { rate(r, v) }
        }
        BigButton(title: "Clear RPE", fill: .ink, enabled: s.rpe != nil) { rate(r, nil) }.padding(.top, 10)
    }

    private func rate(_ r: SetRef, _ v: Double?) {
        store.updateSet(r.exID, r.setID) { $0.rpe = v }
        dismiss()
    }

    private func removeExercise(_ ex: ExerciseEntry) -> some View {
        let done = ex.sets.filter(\.done).count
        let n = done > 0 ? done : ex.sets.count
        let sets = "\(n) \(done > 0 ? "logged" : "planned") \(n == 1 ? "set" : "sets")"
        return question("Remove \(ex.name)?", "This removes \(sets)\(ex.note.isEmpty ? "" : " and the note") from this workout.",
                        yes: "Remove exercise") { end(.removeExercise(ex.id)) }
    }

    @ViewBuilder
    private func question(_ title: String, _ detail: String, yes: String, action: @escaping () -> Void) -> some View {
        SheetHeading(title: title, detail: detail)
        VStack(spacing: 10) {
            BigButton(title: yes, fill: .destructive, action: action)
            BigButton(title: "Cancel", fill: .ink) { dismiss() }
        }
        .padding(.top, 14)
    }

    // MARK: Forms

    /// Cancel, title, Save over one text field. Only Save writes.
    private func form(_ title: String, label: String, canSave: Bool, save: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SheetBar(title: title, cancel: { dismiss() }, done: "Save", enabled: canSave) {
                save()
                store.flushSave(wait: false)
                dismiss()
            }
            NameField(label: label, text: $text, focus: $typing)
        }
        .onAppear { typing = true }
    }

    private var reorder: some View {
        OrderList(items: store.active?.exercises ?? [], name: \.name, detail: { ex in
            let done = ex.sets.filter(\.done).count
            return ex.sets.contains { $0.id == next } ? "Up next" : done > 0 ? "\(done) logged" : "Not started"
        }, cancel: { dismiss() }) { order in
            let ids = order.map(\.id)
            store.active?.exercises.sort { (ids.firstIndex(of: $0.id) ?? .max) < (ids.firstIndex(of: $1.id) ?? .max) }
            store.flushSave(wait: false)
            dismiss()
        }
    }

    // MARK: Pieces

    private var cancel: some View { BigButton(title: "Cancel", fill: .ink) { dismiss() }.padding(.top, 10) }

    private func small(_ s: String) -> some View {
        Text(s).font(.text(14).monospacedDigit()).foregroundStyle(Color.tallyMuted).frame(minHeight: 19).padding(.top, 8)
    }

    private func twoLines<T: View>(_ title: String, _ detail: String, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.strong(17)).foregroundStyle(Color.tallyInk)
                Text(detail).font(.text(14).monospacedDigit()).foregroundStyle(Color.tallyMuted)
            }
            Spacer(minLength: 8)
            trailing().accessibilityHidden(true)
        }
        .frame(minHeight: 69 * max(1, ScreenFit.shared.factor))
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline() }
    }
}

/// A workout from an earlier run was found (E05). Later keeps it, folded into the bar.
struct ResumeSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let w = store.active {
                SheetHeading(title: "Resume \(w.name)?", detail: detail(w)).padding(.bottom, 4)
                BigButton(title: "Resume workout") { store.resumeWorkout(); dismiss() }
                BigButton(title: "Later", fill: .ink) { dismiss() }
            }
        }
        .fittedSheet()
    }

    private func detail(_ w: Workout) -> String {
        let logged = "\(w.loggedSetCount) of \(w.plannedSetCount) sets logged."
        guard w.plannedSetCount > 0 else { return "No exercises yet." }
        guard let n = store.nextSet(in: w), let ex = w.exercises.first(where: { $0.id == n.exID }),
              let i = ex.sets.firstIndex(where: { $0.id == n.setID }) else { return logged }
        return "\(logged) Continue with \(ex.name), set \(i + 1)."
    }
}
