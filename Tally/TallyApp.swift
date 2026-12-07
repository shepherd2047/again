import SwiftUI
import UIKit

@main
struct TallyApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(.tallyAccent)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        // A VStack rather than a safe-area inset: every tab's content (including
        // bottom-pinned buttons) then ends exactly at the top of the tab bar.
        VStack(spacing: 0) {
            // The system tab view (its own bar hidden; `TallyTabBar` below is the bar) keeps each
            // tab's scroll position and pushed screens, but takes the tabs that are not showing
            // out of the window, so they cost nothing while a workout is being logged or a sheet
            // opens over it. A tab is built the first time it is opened.
            TabView(selection: $store.tab) {
                Tab(value: AppTab.workout) {
                    tab { if store.active != nil { WorkoutView() } else { StartView() } }
                }
                Tab(value: AppTab.dashboard) { tab { DashboardTab() } }
                Tab(value: AppTab.history) { tab { HistoryView() } }
                Tab(value: AppTab.progress) { tab { ProgressTab() } }
            }
            .frame(maxHeight: .infinity)
            // A live workout keeps running on every other tab; this bar shows it and leads back.
            if showsWorkoutBar {
                LiveWorkoutBar()
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if store.pad.focus == nil {
                TallyTabBar(selection: $store.tab, liveWorkout: store.active != nil)
                    .transition(.move(edge: .bottom))
            }
        }
        .dialBackground()
        .animation(.snappy(duration: 0.25), value: store.pad.focus != nil)
        .animation(.snappy(duration: 0.25), value: showsWorkoutBar)
        .onChange(of: store.tab) { _, tab in
            // Back on the workout, the rest panel speaks for itself.
            if tab == .workout { store.rest.acknowledgeFinish() }
        }
        .fullScreenCover(item: $store.summary) { SummarySheet(workout: $0) }
        .alert("Workout data", isPresented: Binding(get: { store.storageProblem != nil },
                                                    set: { if !$0 { store.storageProblem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.storageProblem ?? "")
        }
        .onAppear { applyAppearance() }
        .onChange(of: store.settings.appearance) { applyAppearance() }
    }

    /// Any tab but Workout, while a workout is live (and the number pad is closed).
    private var showsWorkoutBar: Bool {
        store.active != nil && store.tab != .workout && store.pad.focus == nil
    }

    private func tab<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbarVisibility(.hidden, for: .tabBar)
    }

    /// Window-level override, so sheets follow and "Automatic" returns to the system setting at once.
    private func applyAppearance() {
        let style: UIUserInterfaceStyle = switch store.settings.appearance {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

struct TallyTabBar: View {
    @Binding var selection: AppTab
    var liveWorkout: Bool

    private let items: [(AppTab, String, String)] = [
        (.workout, "Workout", "dumbbell"),
        (.dashboard, "Dashboard", "gauge.with.dots.needle.50percent"),
        (.history, "History", "calendar"),
        (.progress, "Progress", "chart.line.uptrend.xyaxis"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { tab, title, symbol in
                let on = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .frame(height: 24)
                            .overlay(alignment: .topTrailing) {
                                if tab == .workout, liveWorkout {
                                    Circle().fill(Color.tallyAccent).frame(width: 7, height: 7)
                                        .offset(x: 5, y: -1)
                                }
                            }
                        Text(title).font(.text(11, on ? .semibold : .medium))
                        Circle().fill(Color.tallyAccent).frame(width: 4, height: 4).opacity(on ? 1 : 0)
                    }
                    .foregroundStyle(on ? Color.tallyInk : Color.tallyMuted.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .workout && liveWorkout ? "\(title), in progress" : title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .background(Dial.bgBottom.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Hairline() }
    }
}
