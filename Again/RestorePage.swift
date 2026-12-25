import SwiftUI

/// Settings > Restore from a backup (#48): the daily copies and the copies made before each restore.
struct RestorePage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Nil while they are being read.
    @State private var backups: [SaveFile.Backup]?
    @State private var chosen: SaveFile.Backup?
    /// Read again after a restore: there is a new copy.
    @State private var reading = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack { BackButton(title: "Settings") { dismiss() }; Spacer() }
                .padding(.horizontal, Page.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Restore from a backup").padding(.top, 12).padding(.bottom, 12)
                    if let backups {
                        if backups.isEmpty {
                            note("No backups yet. The app makes one a day.")
                        } else {
                            ForEach(backups) { row($0) }
                            note("Your data as it is now is copied before anything is restored.").padding(.top, 10)
                        }
                    } else {
                        note("Reading backups…")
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
        .task(id: reading) {
            let file = store.file
            backups = await Task.detached(priority: .userInitiated) { file.restoreList() }.value
            #if DEBUG
            // -restoreSheet [n]: opens the n-th usable one.
            let args = ProcessInfo.processInfo.arguments
            if reading == 0, let i = args.firstIndex(of: "-restoreSheet") {
                let n = i + 1 < args.count ? Int(args[i + 1]) ?? 0 : 0
                let usable = backups?.filter { if case .usable = $0.content { true } else { false } } ?? []
                if usable.indices.contains(n) { chosen = usable[n] }
            }
            #endif
        }
        .sheet(item: $chosen, onDismiss: { reading += 1 }) { RestoreSheet(backup: $0) }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.text(17, .regular)).lineSpacing(3).foregroundStyle(Color.againMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func row(_ b: SaveFile.Backup) -> some View {
        switch b.content {
        case .usable(let s):
            Button { chosen = b } label: {
                TwoSided(title: Self.title(b),
                         detail: [b.kind == .beforeRestore ? Self.moment(b.made) : nil, s.latest.map { "Latest workout \(Self.day($0))" }]
                             .compactMap { $0 }.joined(separator: "\n"),
                         value: ExerciseUses.workouts(s.workouts))
            }
            .buttonStyle(RowPressStyle())
        case .unreadable, .newer:
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title(b)).font(.strong(17)).foregroundStyle(Color.againMuted)
                Text(b.content == .newer ? "Not usable: from a newer version of the app" : "Not usable: it can’t be read")
                    .font(.text(14)).foregroundStyle(Color.againMuted)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 69, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline() }
            .accessibilityElement(children: .combine)
        }
    }

    static func title(_ b: SaveFile.Backup) -> String { b.kind == .daily ? day(b.made) : "Before a restore" }
    static func day(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated).year()) }
    static func moment(_ d: Date) -> String { "\(day(d)), \(d.formatted(date: .omitted, time: .shortened))" }
}

/// What restoring this copy would do, and doing it.
struct RestoreSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let backup: SaveFile.Backup

    private enum Phase: Equatable {
        case reading, confirm, restoring, failed, gone, refused(String), restored(Int)
    }

    @State private var phase: Phase = .reading
    @State private var snapshot: Store.Snapshot?
    /// Workouts there are now that the backup doesn't have.
    @State private var missing = 0

    var body: some View {
        VStack(spacing: 10) {
            switch phase {
            case .reading:
                heading("Reading backup", title)
                BigButton(title: "Cancel", fill: .ink) { dismiss() }
            case .gone:
                heading("Can’t read this backup", "Nothing was changed.")
                BigButton(title: "Back") { dismiss() }
            case .refused(let why):
                heading("Can’t restore now", why)
                BigButton(title: "Back") { dismiss() }
            case .confirm, .restoring:
                if let snapshot { preview(snapshot) }
            case .failed:
                heading("Not restored", "Your data is unchanged.")
                BigButton(title: "Retry", action: restore)
                BigButton(title: "Cancel", fill: .ink) { dismiss() }
            case .restored(let n):
                heading("Restored", ExerciseUses.workouts(n))
                BigButton(title: "Done") { dismiss() }
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled(phase == .restoring)
        .task { await read() }
    }

    private var title: String {
        backup.kind == .daily ? "Backup of \(RestorePage.day(backup.made))" : "Copy made before a restore, \(RestorePage.moment(backup.made))"
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        SheetHeading(title: title, detail: detail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
    }

    private func effect(_ s: Store.Snapshot) -> String {
        var lines = [
            title,
            "Now: \(ExerciseUses.workouts(store.finished.count))\nBackup: \(ExerciseUses.workouts(s.finished.count))",
            missing == 0 ? "Every workout you have now is in this backup."
                : missing == 1 ? "1 workout you have now is not in this backup."
                : "\(missing) workouts you have now are not in this backup.",
            "Workouts, templates and your own exercises are replaced by the backup’s. Settings stay as they are.",
        ]
        if s.active != nil { lines.append("The unfinished workout in this backup is not brought back.") }
        return lines.joined(separator: "\n\n")
    }

    @ViewBuilder private func preview(_ s: Store.Snapshot) -> some View {
        heading("Restore this backup?", effect(s))
        BigButton(title: phase == .restoring ? "Restoring…" : "Restore", fill: .destructive, enabled: phase == .confirm, action: restore)
        BigButton(title: "Cancel", fill: .ink, enabled: phase == .confirm) { dismiss() }
    }

    private func read() async {
        guard phase == .reading else { return }
        if let why = store.restoreRefusal { phase = .refused(why); return }
        let url = backup.url
        guard let s = await Task.detached(priority: .userInitiated, operation: { try? SaveFile.read(url) }).value else {
            phase = .gone
            return
        }
        let ids = Set(s.finished.map(\.id))
        missing = store.finished.reduce(0) { ids.contains($1.id) ? $0 : $0 + 1 }
        snapshot = s
        phase = .confirm
    }

    private func restore() {
        guard let snapshot, phase != .restoring else { return }
        phase = .restoring
        Task {
            switch await store.restore(snapshot) {
            case .restored:
                phase = .restored(snapshot.finished.count)
                Speech.say("Restored, \(ExerciseUses.workouts(snapshot.finished.count))")
            case .failed: phase = .failed
            case .refused(let why): phase = .refused(why)
            }
        }
    }
}
