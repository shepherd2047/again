import SwiftUI

/// The live workout on the History and Progress tabs (design H05, P12): its name and clock above the tab
/// bar, and the way back. While resting the second line also counts down, and says "Rest over" for a
/// minute after (the haptic still fires from `RestTimer`, whichever tab is open).
struct LiveWorkoutBar: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let w = store.active {
            Button { store.resumeWorkout() } label: {
                PairStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(w.name.isEmpty ? "Workout" : w.name)
                            // The bar stands over the page: its text and a long name only grow so far.
                            .font(.bounded(17, .regular))
                            .foregroundStyle(Color.tallyInk)
                            .multilineTextAlignment(.leading)
                            .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                            .accessibilityLabel(w.name.isEmpty ? "Workout" : w.name)
                            .frame(minHeight: 21)
                        TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                            Text(status(w, now: ctx.date))
                                .font(.bounded(14, .medium).monospacedDigit())
                                .foregroundStyle(Color.tallyMuted)
                                .multilineTextAlignment(.leading)
                                .frame(minHeight: 19)
                                .accessibilityLabel(spoken(w, now: ctx.date))
                        }
                    }
                    if !ScreenFit.isLarge { Spacer(minLength: 8) }
                    Text("Resume").font(.strong(17)).foregroundStyle(Color.tallyAccent).fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Color.tallySoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Back to the workout")
        }
    }

    /// The same without what changes every second.
    private func spoken(_ w: Workout, now: Date) -> String {
        let rest = store.rest
        let time = "Workout time, \(Fmt.spoken(now.timeIntervalSince(w.start)))"
        return rest.isActive ? "\(time), \(rest.isPaused ? "rest paused" : "resting")" : rest.finishedRecently(at: now) ? "\(time), rest over" : time
    }

    private func status(_ w: Workout, now: Date) -> String {
        let rest = store.rest
        let clock = Fmt.elapsed(now.timeIntervalSince(w.start))
        if rest.isActive { return "\(clock) · \(rest.isPaused ? "Rest paused" : "Rest") \(Fmt.clock(rest.remaining(at: now)))" }
        return rest.finishedRecently(at: now) ? "\(clock) · Rest over" : clock
    }
}
