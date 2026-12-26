import SwiftUI

// The rest, directly under the set it follows: the time left and 16 plates that fill, large to small.
// A tap opens the controls under it. No words; VoiceOver says them.

enum RestPlates {
    static let count = 16

    /// How many are solid after this share of the rest has passed.
    static func filled(passed: Double, over: Bool) -> Int {
        over ? count : 1 + Int((Double(count - 1) * min(1, max(0, passed))).rounded(.down))
    }
}

/// "1 minute, 30 seconds": `Fmt.spoken` leaves out the seconds.
func spokenRest(_ seconds: Double) -> String {
    Duration.seconds(Int(seconds)).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
}

extension RestTimer {
    /// "1:48" while it runs, "+0:20" after it ran out.
    func clockText(at now: Date) -> String {
        isOver ? "+" + Fmt.clock(Double(overFor(at: now))) : Fmt.clock(remaining(at: now).rounded(.up))
    }

    func spokenClock(at now: Date) -> String {
        if isOver { return "over, \(spokenRest(Double(overFor(at: now)))) ago" }
        return "\(spokenRest(remaining(at: now).rounded(.up))) left\(isPaused ? ", paused" : "")"
    }
}

struct RestRow: View {
    let rest: RestTimer
    let open: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let filled = RestPlates.filled(passed: 1 - rest.progress(at: ctx.date), over: rest.isOver)
            Button(action: onTap) {
                HStack(spacing: 12) {
                    Text(rest.clockText(at: ctx.date))
                        .font(.system(size: min(ScreenFit.shared.factor, 1.6) * 23, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Color.againAccent)
                        .fixedSize()
                        .frame(minWidth: 70, alignment: .leading)
                    HStack(spacing: 0) {
                        ForEach(0..<RestPlates.count, id: \.self) { i in
                            if i > 0 { Spacer(minLength: 1) }
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(i < filled ? Color.againAccent : .againRestPale)
                                .frame(width: 12 - 0.4 * CGFloat(i), height: 28 - 1.33 * CGFloat(i))
                        }
                    }
                    .animation(calm ? nil : .easeInOut(duration: 0.4), value: filled)
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 32)
                // 44 pt to the finger, 32 to the eye.
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .padding(.vertical, -6)
            }
            .buttonStyle(RowPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rest timer")
            .accessibilityValue(rest.spokenClock(at: ctx.date))
            .accessibilityHint(open ? "Closes the rest controls" : "Opens the rest controls")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("rest-row")
        }
    }
}

/// Opened under the row: this rest on top, the length for this exercise below.
struct RestControls: View {
    let rest: RestTimer
    /// The chosen length.
    let current: Int
    let choose: (Int) -> Void

    private var choices: [Int] {
        RestLength.choices.contains(current) ? RestLength.choices : (RestLength.choices + [current]).sorted()
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                action("15 seconds less", id: "rest-less", off: rest.isOver) { rest.adjust(by: -15) } label: { Text("−15") }
                action(rest.isPaused ? "Resume rest" : "Pause rest", id: "rest-pause", off: rest.isOver) { rest.togglePause() } label: {
                    Image(systemName: rest.isPaused ? "play.fill" : "pause.fill")
                }
                action("Restart rest", id: "rest-restart") { rest.restart() } label: { Image(systemName: "arrow.counterclockwise") }
                action("Skip rest", id: "rest-skip") { rest.skip() } label: { Image(systemName: "forward.end.fill") }
                action("15 seconds more", id: "rest-more", off: rest.isOver) { rest.adjust(by: 15) } label: { Text("+15") }
            }
            .foregroundStyle(Color.againAccent)
            HStack(spacing: 6) {
                ForEach(choices, id: \.self) { s in
                    let on = s == current
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    Button { choose(s) } label: {
                        Text(Fmt.clock(Double(s)))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(on ? Color.againSetPanel : .againInk)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? Color.againAccent : .clear, in: shape)
                            .contentShape(shape)
                    }
                    .accessibilityLabel("Rest \(spokenRest(Double(s)))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("rest-\(s)")
                }
            }
        }
        .font(.system(size: min(ScreenFit.shared.factor, 1.5) * 16.5, weight: .bold).monospacedDigit())
        .buttonStyle(RowPressStyle())
    }

    private func action<L: View>(_ name: String, id: String, off: Bool = false, _ run: @escaping () -> Void,
                                 @ViewBuilder label: () -> L) -> some View {
        Button { UISelectionFeedbackGenerator().selectionChanged(); run() } label: {
            label().frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .disabled(off)
        .opacity(off ? 0.32 : 1)
        .accessibilityLabel(name)
        .accessibilityIdentifier(id)
    }
}
