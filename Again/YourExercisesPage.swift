import SwiftUI

/// Settings > Your exercises (#58): the owner's own ones, to rename, remove and bring back.
struct YourExercisesPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var counts = ExerciseUses()
    @State private var acting: Acting?

    struct Acting: Identifiable {
        var id = UUID()
        var name: String
        var page: ExerciseSheet.Phase = .menu
    }

    var body: some View {
        let _ = counts.update(store)
        VStack(spacing: 0) {
            HStack { BackButton(title: "Settings") { dismiss() }; Spacer() }
                .padding(.horizontal, Page.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Your exercises").padding(.top, 12).padding(.bottom, 12)
                    if counts.own.isEmpty, counts.removed.isEmpty {
                        Text("Exercises you create will appear here.")
                            .font(.text(17, .regular)).foregroundStyle(Color.againMuted)
                    }
                    ForEach(counts.own, id: \.self) { name in
                        Button { acting = Acting(name: name) } label: {
                            TwoSided(title: name, value: counts.text(name))
                        }
                        .buttonStyle(RowPressStyle())
                        .accessibilityHint("Rename or remove")
                    }
                    if !counts.removed.isEmpty {
                        SectionLabel(text: "Removed").padding(.top, 20).padding(.bottom, 10)
                        ForEach(counts.removed, id: \.self) { removedRow($0) }
                    }
                }
                // Also with only a line of text in it, which would otherwise be centred.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $acting) { ExerciseSheet(name: $0.name, phase: $0.page) }
        #if DEBUG
        // -exerciseSheet menu|rename|remove|bringBackFailed, -exerciseName <name>
        .task {
            let args = ProcessInfo.processInfo.arguments
            func value(_ flag: String) -> String? {
                args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            }
            counts.update(store)
            guard let page = value("-exerciseSheet").flatMap(ExerciseSheet.Phase.init(argument:)),
                  let name = value("-exerciseName") ?? counts.own.first else { return }
            acting = Acting(name: name, page: page)
        }
        #endif
    }

    private func removedRow(_ name: String) -> some View {
        PairStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.strong(17)).foregroundStyle(Color.againInk)
                Text(counts.text(name)).font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted)
            }
            .accessibilityElement(children: .combine)
            if !ScreenFit.isLarge { Spacer(minLength: 8) }
            SheetTextButton(title: "Bring back", edge: .trailing) { bringBack(name) }
                .accessibilityLabel("Bring back \(name)")
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 69)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func bringBack(_ name: String) {
        Task {
            if await store.bringBackExercise(named: name) { Speech.say("\(name) brought back") }
            else { acting = Acting(name: name, page: .failed(.bringBack)) }
        }
    }
}

/// The names and their workout counts, gone through once per change of history, not per redraw.
@MainActor
final class ExerciseUses {
    private(set) var own: [String] = []
    private(set) var removed: [String] = []
    private var counts: [String: Int] = [:]
    private var key = ""

    func update(_ store: Store) {
        let all = store.finished, custom = store.customExercises  // observed even when nothing is rebuilt
        let k = "\(store.historyVersion)|\(all.count)|\(custom.count)"
        guard k != key else { return }
        key = k
        counts = Store.uses(all, custom)
        func names(_ hidden: Bool) -> [String] {
            var seen = Set<String>()
            return custom.filter { $0.isHidden == hidden && seen.insert(Store.ownNames(one: $0.name)).inserted }
                .map(\.name)
                .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
        own = names(false)
        removed = names(true)
    }

    func text(_ name: String) -> String { Self.workouts(counts[Store.ownNames(one: name)] ?? 0) }

    nonisolated static func workouts(_ n: Int) -> String { n == 1 ? "1 workout" : "\(n) workouts" }
}

/// The sheet for one own exercise: what to do with it, its new name, or whether to remove it.
struct ExerciseSheet: View {
    enum Action: Equatable { case rename, remove, bringBack }
    enum Phase: Equatable {
        case menu, rename, remove, failed(Action)

        #if DEBUG
        init?(argument: String) {
            switch argument {
            case "menu": self = .menu
            case "rename": self = .rename
            case "remove": self = .remove
            case "failed": self = .failed(.rename)
            default: return nil
            }
        }
        #endif
    }

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    @State var phase: Phase
    @State private var new = ""
    @State private var facts: Facts?
    @State private var busy = false
    @FocusState private var typing: Bool

    /// What needs all of history, found once when the sheet opens.
    private struct Facts {
        var inUse: Set<String>
        var used: Bool
        var workouts: Int
        var live: Bool
        var templates: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let reason = store.readOnlyReason, phase != .menu {
                heading("Can’t change exercises", reason)
                BigButton(title: "Back") { dismiss() }
            } else if let facts {
                switch phase {
                case .menu: menu(facts)
                case .rename: renameForm(facts)
                case .remove: removal(facts)
                case .failed(let action): failure(action)
                }
            }
        }
        .disabled(busy)
        .fittedSheet()
        .interactiveDismissDisabled(busy)
        .onAppear(perform: look)
    }

    private func look() {
        guard facts == nil else { return }
        let mine = Store.means(name, store.customExercises)
        new = name
        facts = Facts(inUse: store.namesInUse(besides: name),
                      used: Store.isUsed(name, in: store.snapshot),
                      workouts: Store.uses(store.finished, store.customExercises)[Store.ownNames(one: name)] ?? 0,
                      live: store.active?.exercises.contains { mine($0.name) } ?? false,
                      templates: store.templates.contains { $0.items.contains { mine($0.exerciseName) } })
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        SheetHeading(title: title, detail: detail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
    }

    @ViewBuilder private func menu(_ facts: Facts) -> some View {
        SheetHeading(title: name, detail: "In \(ExerciseUses.workouts(facts.workouts))")
        VStack(spacing: 0) {
            SheetRow(title: "Rename", leads: true) { phase = .rename }
            SheetRow(title: "Remove…", destructive: true) { phase = .remove }
        }
        BigButton(title: "Cancel", fill: .ink) { dismiss() }
    }

    @ViewBuilder private func renameForm(_ facts: Facts) -> some View {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        let problem = busy ? nil : store.renameProblem(name, to: new, used: facts.inUse)
        SheetBar(title: "Rename", cancel: { dismiss() }, done: busy ? "Saving…" : "Save",
                 enabled: !busy && problem == nil && trimmed != name) { run(.rename) }
        NameField(label: "Name", text: $new, error: problem, focus: $typing)
            .autocorrectionDisabled()
            .accessibilityLabel("Name")
            .padding(.top, 8)
        Text(shows(facts))
            .font(.text(17, .regular)).lineSpacing(3).foregroundStyle(Color.againMuted)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { typing = true }
    }

    /// "12 workouts and your templates will show the new name."
    private func shows(_ facts: Facts) -> String {
        var places: [String] = []
        if facts.workouts > 0 { places.append(ExerciseUses.workouts(facts.workouts)) }
        if facts.live { places.append("your current workout") }
        if facts.templates { places.append("your templates") }
        guard !places.isEmpty else { return "No workouts use it yet." }
        let all = places.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        return all.prefix(1).uppercased() + all.dropFirst() + " will show the new name."
    }

    @ViewBuilder private func removal(_ facts: Facts) -> some View {
        heading("Remove \(name)?",
                facts.used ? "Past workouts stay as they are. It won’t be offered when you add exercises, and you can bring it back here."
                    : "No workout or template uses it. It will be deleted.")
        BigButton(title: busy ? "Removing…" : "Remove exercise", fill: .destructive, enabled: !busy) { run(.remove) }
        BigButton(title: "Cancel", fill: .ink) { dismiss() }
    }

    @ViewBuilder private func failure(_ action: Action) -> some View {
        let title = switch action {
        case .rename: "Exercise not renamed"
        case .remove: "Exercise not removed"
        case .bringBack: "Exercise not brought back"
        }
        heading(title, "Your exercises and workouts are unchanged.")
        BigButton(title: busy ? "Saving…" : "Retry", enabled: !busy) { run(action) }
        BigButton(title: "Cancel", fill: .ink) { dismiss() }
    }

    private func run(_ action: Action) {
        guard !busy else { return }
        busy = true
        typing = false
        let new = new
        Task {
            let ok = switch action {
            case .rename: await store.renameExercise(name, to: new)
            case .remove: await store.removeExercise(named: name)
            case .bringBack: await store.bringBackExercise(named: name)
            }
            if ok { return dismiss() }
            busy = false
            // The name may have been taken while this waited: then the field says so.
            if action == .rename {
                let inUse = store.namesInUse(besides: name)
                facts?.inUse = inUse
                if store.renameProblem(name, to: new, used: inUse) != nil { phase = .rename; return }
            }
            phase = .failed(action)
        }
    }
}
