import SwiftUI
import UIKit

@main
struct TallyApp: App {
    @State private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(.tallyAccent)
        }
        // Write pending changes before the app can be suspended or killed. Inactive starts the
        // write; background waits for it to finish.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .inactive: store.flushSave(wait: false)
            case .background: store.flushSave(wait: true)
            default: break
            }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    /// Just saved; its summary opens once the ending sheet has gone.
    @State private var saved: Workout?
    /// The recovery sheet is up or leaving: the question about resuming waits for it.
    @State private var recovering = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var store = store
        // A VStack rather than a safe-area inset: every tab's content (including
        // bottom-pinned buttons) then ends exactly at the top of the tab bar.
        VStack(spacing: 0) {
            ZStack {
                tab(.workout) {
                    if showsLive { WorkoutView() } else { StartView() }
                }
                tab(.history) { HistoryView() }
                tab(.progress) { ProgressTab() }
            }
            .frame(maxHeight: .infinity)
            // A live workout keeps running on every other tab; this bar shows it and leads back.
            if showsWorkoutBar, !pageOpen {
                LiveWorkoutBar()
                    .padding(.horizontal, Page.margin)
                    .padding(.vertical, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !(showsLive && store.tab == .workout), !pageOpen {
                TallyTabBar(selection: $store.tab, liveWorkout: store.active != nil)
                    .transition(.move(edge: .bottom))
            }
        }
        .dialBackground()
        .overlay { if store.recovery != nil { Color.tallyBackground.ignoresSafeArea() } }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ScreenFit.shared.width = $0 }
        .onChange(of: typeSize, initial: true) { _, size in ScreenFit.shared.use(size) }
        .animation(.snappy(duration: 0.25), value: showsLive)
        .animation(.snappy(duration: 0.25), value: showsWorkoutBar)
        .onChange(of: store.tab) { _, tab in
            // Back on the workout, the rest panel speaks for itself.
            if tab == .workout { store.rest.acknowledgeFinish() }
        }
        // Up here, not on the workout screen: that screen is gone once the workout is saved.
        .sheet(item: $store.ending, onDismiss: {
            if let w = saved { saved = nil; store.summary = w }
        }) { EndWorkoutSheet(request: $0, saved: $saved) }
        .sheet(isPresented: Binding(get: { store.recovery != nil }, set: { _ in }), onDismiss: { recovering = false }) {
            RecoverySheet().onAppear { recovering = true }
        }
        .sheet(isPresented: Binding(get: { store.offerResume && store.recovery == nil && !recovering },
                                    set: { if !$0 { store.offerResume = false } })) { ResumeSheet() }
        .restReminderQuestion(store.rest)
        .fullScreenCover(item: $store.summary) { SummarySheet(workout: $0) }
        .alert("Workout data", isPresented: Binding(get: { store.storageProblem != nil },
                                                    set: { if !$0 { store.storageProblem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.storageProblem ?? "")
        }
        .onAppear {
            applyAppearance()
            #if DEBUG
            // -window 320x568 lays the app out as on a smaller phone, sheets included.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-window"), i + 1 < args.count {
                let s = args[i + 1].split(separator: "x").compactMap { Double($0) }
                for scene in UIApplication.shared.connectedScenes where s.count == 2 {
                    (scene as? UIWindowScene)?.windows.forEach { $0.frame = CGRect(x: 41, y: 62, width: s[0], height: s[1]) }
                }
            }
            #endif
        }
        .onChange(of: store.settings.appearance) { applyAppearance() }
    }

    /// The live workout fills the Train tab (no tab bar) until it is minimised.
    private var showsLive: Bool { store.active != nil && !store.workoutMinimized }

    private var pageOpen: Bool {
        store.trainPageOpen && store.tab == .workout || store.historyPageOpen && store.tab == .history
    }

    /// While a workout is live, on the other tabs. Train has its own Resume button (T03).
    private var showsWorkoutBar: Bool { store.active != nil && store.tab != .workout }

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
        (.workout, "Train", "dumbbell"),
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
                            .font(.system(size: 18, weight: .semibold))
                            .frame(height: 24)
                        // Tab names stop growing at 16 so three fit side by side.
                        Text(title).font(.system(size: min(16, 13 * ScreenFit.shared.factor), weight: on ? .bold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(on ? Color.tallyAccent : Color.tallyMuted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .workout && liveWorkout ? "\(title), in progress" : title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 2)
        .background(Dial.bgBottom.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Hairline() }
    }
}
