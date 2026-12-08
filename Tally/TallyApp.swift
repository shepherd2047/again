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
        // The bars float: each tab's content scrolls under them, so the glass has something to show.
        ZStack {
            tab(.workout) {
                if store.active != nil { WorkoutView() } else { StartView() }
            }
            tab(.dashboard) { DashboardTab() }
            tab(.history) { HistoryView() }
            tab(.progress) { ProgressTab() }
        }
        .frame(maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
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
        }
        .dialBackground()
        .animation(.snappy(duration: 0.25), value: store.pad.focus != nil)
        .animation(.snappy(duration: 0.25), value: showsWorkoutBar)
        .onChange(of: store.tab) { _, tab in
            // Back on the workout, the rest panel speaks for itself.
            if tab == .workout { store.rest.acknowledgeFinish() }
        }
        .fullScreenCover(item: $store.summary) { SummarySheet(workout: $0) }
        .onAppear { applyAppearance() }
        .onChange(of: store.settings.appearance) { applyAppearance() }
    }

    /// Any tab but Workout, while a workout is live (and the number pad is closed).
    private var showsWorkoutBar: Bool {
        store.active != nil && store.tab != .workout && store.pad.focus == nil
    }

    /// Every tab stays alive so each keeps its scroll position and pushed screens.
    private func tab<Content: View>(_ t: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let on = store.tab == t
        return content()
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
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
                    }
                    .foregroundStyle(on ? Color.tallyAccent : Color.tallyMuted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .workout && liveWorkout ? "\(title), in progress" : title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .glass(Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }
}
