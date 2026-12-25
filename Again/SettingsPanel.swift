import SwiftUI

/// The small sheet over Settings (design S02-S15). Choosing saves and closes; Cancel or a swipe down
/// leaves everything as it was. A failed save says so and keeps the change to try again (S13).
struct SettingsPanel: View {
    enum Page: String, Identifiable {
        case name, goal, unit, rest, lastTime, appearance, clearSamples, addSamples, export
        var id: String { rawValue }
    }

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let page: Page

    /// What a retry repeats.
    @State private var change: (() async -> Bool)?
    @State private var busy = false
    /// Stays on during a retry, so the page doesn't fall back to the form.
    @State private var failed = false
    @State private var name = ""
    @FocusState private var typing: Bool
    /// Reminders can be asked for (or are off); offered under the rest times.
    @State private var question: ReminderQuestion?
    @State private var showsQuestion = false

    private enum Export { case preparing, failed, shared }
    @State private var export: Export = .preparing
    @State private var attempt = 0
    @State private var files: SharedFiles?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if failed {
                failure
            } else if showsQuestion, let question {
                ReminderPage(question: question) { dismiss() }
            } else {
                content
            }
        }
        .disabled(busy)
        .fittedSheet()
        .interactiveDismissDisabled(busy)
        .shareSheet($files) { how in
            switch how {
            case .completed: export = .shared
            case .cancelled: dismiss()
            case .failed: export = .failed
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let s = store.settings
        switch page {
        case .name: nameForm
        case .goal: choices("Weekly goal", Array(1...7), s.weeklyGoal, Self.goalText) { $0.weeklyGoal = $1 }
        case .unit: choices("Weight unit", WeightUnit.allCases, s.unit, { "\($0.rawValue) · \($0.distanceLabel)" }) { $0.unit = $1 }
        case .rest:
            choices("Rest timer", [0, 60, 90, 120, 180], s.restSeconds, Self.restText, cancel: false) { $0.restSeconds = $1 }
            if let question {
                SheetRow(title: question == .off ? "Notifications are off" : "Rest reminders", leads: true) { showsQuestion = true }
            }
            cancel
                .task { question = await store.rest.reminderQuestion() }
        case .lastTime: choices("Last time", LastTimeMode.allCases, s.lastTime, Self.lastTimeText) { $0.lastTime = $1 }
        case .appearance: choices("Appearance", Appearance.allCases, s.appearance, Self.appearanceText) { $0.appearance = $1 }
        case .clearSamples where store.readOnlyReason != nil: readOnly("Can’t clear samples")
        case .addSamples where store.readOnlyReason != nil: readOnly("Can’t add samples")
        case .clearSamples:
            VStack(spacing: 10) {
                heading("Clear sample workouts?", "Only sample workouts will be removed. Your own workouts will stay.")
                BigButton(title: "Clear sample workouts", fill: .destructive) { save { await store.clearSamples() } }
                BigButton(title: "Cancel", fill: .ink) { dismiss() }
            }
        case .addSamples:
            VStack(spacing: 10) {
                heading("Add sample workouts?", "About ten weeks of examples for History and Progress. You can clear them any time.")
                BigButton(title: "Add sample workouts") { save { await store.addSamples() } }
                BigButton(title: "Cancel", fill: .ink) { dismiss() }
            }
        case .export: exportPage
        }
    }

    // MARK: Saving

    private func set(_ edit: @escaping (inout Settings) -> Void) {
        var next = store.settings
        edit(&next)
        guard next != store.settings else { return dismiss() }
        save { await store.changeSettings(edit) }
    }

    private func save(_ write: @escaping () async -> Bool) {
        guard !busy else { return }
        change = write
        busy = true
        typing = false
        Task {
            if await write() { return dismiss() }
            busy = false
            failed = true
        }
    }

    private var failure: some View {
        VStack(spacing: 10) {
            switch page {
            case .clearSamples: heading("Samples not cleared", "Your workouts are unchanged.")
            case .addSamples: heading("Samples not added", "Your workouts are unchanged.")
            default: heading("Change not saved", "The original setting is still in use.")
            }
            BigButton(title: busy ? "Saving…" : "Retry", enabled: !busy) { if let change { save(change) } }
            BigButton(title: "Cancel", fill: .ink) { dismiss() }
        }
    }

    /// Said where a setting is chosen when nothing can be saved: it works, but only for now.
    private var notKept: String? { store.readOnlyReason.map { "This change lasts until you close the app. \($0)" } }

    /// Trying would fail every time, so there is only a way back.
    private func readOnly(_ title: String) -> some View {
        VStack(spacing: 10) {
            heading(title, store.readOnlyReason ?? "")
            BigButton(title: "Back to Settings") { dismiss() }
        }
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        SheetHeading(title: title, detail: detail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
    }

    // MARK: One of a few

    private var cancel: some View { BigButton(title: "Cancel", fill: .ink) { dismiss() }.padding(.top, 10) }

    @ViewBuilder
    private func choices<T: Hashable>(_ title: String, _ options: [T], _ current: T, _ text: @escaping (T) -> String,
                                      cancel showsCancel: Bool = true,
                                      _ edit: @escaping (inout Settings, T) -> Void) -> some View {
        SheetHeading(title: title, detail: notKept)
        ForEach(options, id: \.self) { o in
            SheetRow(title: text(o), checked: o == current) { set { edit(&$0, o) } }
        }
        if showsCancel { cancel }
    }

    static func goalText(_ n: Int) -> String { n == 1 ? "1 workout" : "\(n) workouts" }
    static func restText(_ s: Int) -> String { s == 0 ? "Off" : Fmt.clock(Double(s)) }
    static func lastTimeText(_ m: LastTimeMode) -> String { m == .any ? "Any workout" : "Same-named workout" }
    static func appearanceText(_ a: Appearance) -> String { a.rawValue.capitalized }

    // MARK: Name

    @ViewBuilder
    private var nameForm: some View {
        SheetBar(title: "Name", cancel: { dismiss() }, done: "Save") {
            let new = name.trimmingCharacters(in: .whitespacesAndNewlines)
            set { $0.name = new }
        }
        NameField(label: "Optional", text: $name, focus: $typing)
            .textContentType(.givenName)
            .accessibilityLabel("Name, optional")
            .padding(.top, 8)
        if let notKept {
            Text(notKept).font(.text(17)).lineSpacing(3).foregroundStyle(Color.againMuted).padding(.top, 10)
        }
        Text("Clear the field to remove your name.").font(.text(14)).foregroundStyle(Color.againMuted).padding(.top, 6)
            .onAppear {
                name = store.settings.name
                typing = true
            }
    }

    // MARK: Export

    @ViewBuilder
    private var exportPage: some View {
        VStack(spacing: 10) {
            switch export {
            case .preparing:
                heading("Preparing export", "All workouts · JSON")
                BigButton(title: "Preparing…", enabled: false) {}
                    .task(id: attempt) { await prepare() }
            case .failed:
                heading("Couldn’t export", "Your workouts are unchanged. Try creating the JSON file again.")
                BigButton(title: "Retry") {
                    attempt += 1
                    export = .preparing
                }
                BigButton(title: "Cancel", fill: .ink) { dismiss() }
            case .shared:
                heading("Export shared", "The share action completed.")
                BigButton(title: "Done") { dismiss() }
            }
        }
    }

    /// The files are made only now, from the data as it is, and shared only once they are written.
    private func prepare() async {
        guard files == nil else { return }
        do {
            let urls = try await store.makeExport()
            // Closed in the meantime: nobody is left to share it with.
            if Task.isCancelled { urls.forEach(ExportFile.remove) } else { files = SharedFiles(urls: urls) }
        } catch {
            if !Task.isCancelled { export = .failed }
        }
    }
}
