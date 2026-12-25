import SwiftUI

/// The live workout on the History and Progress tabs (design H05, P12): its name and clock above the tab
/// bar, and the way back. While resting the second line also counts down, and says "Rest over" for a
/// minute after (the haptic still fires from `RestTimer`, whichever tab is open).
struct LiveWorkoutBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let w = store.active {
            Button { store.resumeWorkout() } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(w.name.isEmpty ? "Workout" : w.name)
                            .font(.text(17))
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                            .frame(minHeight: 21)
                        TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                            Text(status(w, now: ctx.date))
                                .font(.text(14).monospacedDigit())
                                .foregroundStyle(Color.tallyMuted)
                                .lineLimit(1)
                                .frame(minHeight: 19)
                        }
                    }
                    Spacer(minLength: 8)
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

    private func status(_ w: Workout, now: Date) -> String {
        let rest = store.rest
        let clock = Fmt.elapsed(now.timeIntervalSince(w.start))
        if rest.isActive { return "\(clock) · \(rest.isPaused ? "Rest paused" : "Rest") \(Fmt.clock(rest.remaining(at: now)))" }
        return rest.finishedRecently(at: now) ? "\(clock) · Rest over" : clock
    }
}
