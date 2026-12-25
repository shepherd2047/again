import SwiftUI

/// Settings (design S01, S09), opened from the Train tab. Each row opens a small sheet that saves
/// one thing, on disk first.
struct SettingsSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var panel: SettingsPanel.Page?
    /// A new sheet each time, also while the last one is still closing.
    @State private var opened = 0
    /// The samples were there when Settings opened or were added here, and are gone now.
    @State private var clearedSamples = false
    @State private var path: [Subpage] = []

    private enum Subpage: Hashable { case exercises, restore }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .dialBackground()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Subpage.self) { page in
                    switch page {
                    case .exercises: YourExercisesPage()
                    case .restore: RestorePage()
                    }
                }
        }
        .calmMotion()
        .presentationBackground(Color.againBackground)
        .sheet(item: $panel) { SettingsPanel(page: $0).id(opened) }
        .onChange(of: store.hasSampleData) { _, has in
            clearedSamples = !has
            if !has { UIAccessibility.post(notification: .announcement, argument: "Sample workouts cleared") }
        }
        // The confirmation goes after a while; the row above it already says "Add".
        .task(id: clearedSamples) {
            guard clearedSamples else { return }
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 60 : 5))
            if !Task.isCancelled { withAnimation { clearedSamples = false } }
        }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-yourExercises") { path = [.exercises] }
            if args.contains("-restorePage") { path = [.restore] }
        }
        #endif
    }

    private var list: some View {
        let s = store.settings
        return VStack(spacing: 0) {
            HStack {
                Spacer()
                SheetTextButton(title: "Done") { dismiss() }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, Page.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Settings").padding(.top, 12)
                    section("You")
                    row("Name", s.name.isEmpty ? "Optional" : s.name, .name)
                    row("Weekly goal", SettingsPanel.goalText(s.weeklyGoal), .goal)
                    section("Workout")
                    row("Weight unit", s.unit.rawValue, .unit)
                    row("Rest timer", SettingsPanel.restText(s.restSeconds), .rest)
                    row("Last time", SettingsPanel.lastTimeText(s.lastTime), .lastTime)
                    pageRow("Your exercises", "\(store.customExercises.count { !$0.isHidden })", .exercises)
                    section("App")
                    row("Appearance", SettingsPanel.appearanceText(s.appearance), .appearance)
                    section("Your data")
                    row("Export all workouts", "JSON", .export)
                    pageRow("Restore from a backup", "", .restore)
                    if store.hasSampleData {
                        Button { open(.clearSamples) } label: { SettingLabel(title: "Clear sample data…", destructive: true) }
                            .buttonStyle(RowPressStyle())
                    } else {
                        row("Add sample workouts", "", .addSamples)
                    }
                    if clearedSamples {
                        Text("Sample workouts cleared")
                            .font(.text(17, .regular))
                            .foregroundStyle(Color.againInk)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(Color.againSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .padding(.top, 10)
                    } else {
                        Text("Your workouts stay on this iPhone.")
                            .font(.text(17, .regular))
                            .foregroundStyle(Color.againMuted)
                            .padding(.top, 10)
                    }
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func pageRow(_ title: String, _ value: String, _ page: Subpage) -> some View {
        Button { path.append(page) } label: { SettingLabel(title: title, value: value) }
            .buttonStyle(RowPressStyle())
    }

    private func open(_ page: SettingsPanel.Page) {
        opened += 1
        panel = page
    }

    private func section(_ title: String) -> some View {
        SectionLabel(text: title).padding(.top, 20).padding(.bottom, 10)
    }

    private func row(_ title: String, _ value: String, _ page: SettingsPanel.Page) -> some View {
        Button { open(page) } label: { SettingLabel(title: title, value: value) }
            .buttonStyle(RowPressStyle())
    }
}

/// A 60 pt row: what it is, its value in blue, a chevron. With large text the value goes under it.
struct SettingLabel: View {
    let title: String
    var value = ""
    var destructive = false

    var body: some View {
        let large = ScreenFit.isLarge
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 5))
        HStack(spacing: 5) {
            layout {
                Text(title)
                    .font(.strong(17))
                    .foregroundStyle(destructive ? Color.againError : Color.againInk)
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                if !large { Spacer(minLength: 10) }
                if !value.isEmpty {
                    Text(value).font(.text(16).monospacedDigit()).multilineTextAlignment(large ? .leading : .trailing)
                }
            }
            if large { Spacer(minLength: 10) }
            if !destructive {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
            }
        }
        .foregroundStyle(Color.againAccent)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
