import SwiftUI
import UIKit

// Small pieces of the live workout screen (WorkoutView): the bar's side button, the engraved
// divider, caps labels, the small load drawing beside the plates line, and the reorder sheet.
// They use the shared surfaces from Theme.swift (raised, well, knob), so a change of material
// there reaches them too.

extension Workout {
    /// Sets planned in the workout, logged or not.
    var plannedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    /// Sets logged so far.
    var loggedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }

    /// True once every planned set is logged (and there is at least one).
    var allSetsLogged: Bool { plannedSetCount > 0 && loggedSetCount == plannedSetCount }
}

/// Small uppercase label (12/600, +8 % tracking), muted unless told otherwise.
struct CapLabel: View {
    let text: String
    var color: Color = .tallyMuted

    var body: some View {
        Text(text.uppercased())
            .font(.text(12, .semibold))
            .tracking(1)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// An engraved vertical line cut into the metal: a dark groove with a 1 pt highlight beside it.
struct Groove: View {
    var height: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(scheme == .dark ? Color.black.opacity(0.75) : Color(UIColor(hex: 0x3C2814, alpha: 0.3)))
                .frame(width: 1)
            Rectangle().fill(scheme == .dark ? Color.white.opacity(0.12) : Color.white)
                .frame(width: 1)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The left slot of the workout bar: a raised 86 × 62 capsule with an icon over a short word
/// (End, Cancel, Add).
struct SideButtonLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            Text(title).font(.text(13, .semibold))
        }
        .foregroundStyle(Color.white.opacity(0.92))
        .frame(width: 86, height: 62)
        .pill(red: false)
        .contentShape(Capsule())
    }
}

struct SideButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { SideButtonLabel(title: title, symbol: symbol) }
            .buttonStyle(RowPressStyle())
    }
}

/// "NEXT" in the exercise rail: a small outlined tag after the name.
struct NextTag: View {
    var body: some View {
        Text("NEXT")
            .font(.text(10, .bold))
            .tracking(0.8)
            .foregroundStyle(Color.tallyInk)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 20)
            .overlay(Capsule().strokeBorder(Color.tallyTickMinor, lineWidth: 1))
    }
}

/// A small knob tag ("EDITING") in the current-set panel. Cream, never vermilion.
struct KnobTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.text(11, .bold))
            .tracking(0.9)
            .foregroundStyle(Color.tallyOnKnob)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .knob(Capsule())
    }
}

/// The load drawing at a small size, beside the plates line ("25 + 20 / side"). Same drawings as
/// `LoadGraphic`, without its caption; crossing last time still plays one light haptic and lights
/// the ghost.
struct CompactLoad: View {
    let kind: LoadGraphic.Kind
    let value: Double
    let last: Double?
    let unit: WeightUnit
    var scale: CGFloat = 0.42
    @State private var flash = false

    var body: some View {
        drawing
            .frame(width: 150, height: 100)
            .scaleEffect(scale, anchor: .bottomTrailing)
            .frame(width: 150 * scale, height: 100 * scale, alignment: .bottomTrailing)
            .accessibilityHidden(true)
            .onChange(of: value) { old, new in
                guard let l = last else { return }
                let lower = kind == .assisted
                let crossed = lower ? (old >= l - 0.001 && new < l - 0.001) : (old <= l + 0.001 && new > l + 0.001)
                guard crossed else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeOut(duration: 0.15)) { flash = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    withAnimation(.easeInOut(duration: 0.5)) { flash = false }
                }
            }
    }

    @ViewBuilder
    private var drawing: some View {
        switch kind {
        case .barbell: BarbellDrawing(totalKg: value, lastKg: last, unit: unit, flash: flash)
        case .dumbbell: DumbbellDrawing(totalKg: value, lastKg: last, unit: unit, flash: flash)
        case .machine, .assisted: StackDrawing(totalKg: value, lastKg: last, unit: unit, flash: flash, cable: false)
        case .cable: StackDrawing(totalKg: value, lastKg: last, unit: unit, flash: flash, cable: true)
        case .kettlebell: KettlebellDrawing(kg: value, lastKg: last, flash: flash)
        case .weighted: BeltDrawing(kg: value, lastKg: last, unit: unit, flash: flash)
        case .reps: RepTicksDrawing(reps: Int(value.rounded()), last: last.map { Int($0.rounded()) }, flash: flash)
        case .duration: DurationRingDrawing(seconds: value, best: last, flash: flash)
        case .distance: DistanceTrackDrawing(metres: value, lastMetres: last, unit: unit, flash: flash)
        }
    }

    /// The short load text for the plates line: "25 + 20 / side", "Pin at 70 kg", "24 kg each".
    /// Nil for reps, time and distance, whose value is already the big numeral.
    static func caption(_ kind: LoadGraphic.Kind, value: Double, unit: WeightUnit) -> String? {
        let u = unit.rawValue
        switch kind {
        case .barbell:
            guard let plates = BarbellLoad.perSide(value, unit) else { return nil }
            return plates.isEmpty ? "Empty bar" : groupedList(plates.map(\.weight)) + " / side"
        case .dumbbell: return "\(Fmt.number(unit.fromKg(value))) \(u) each"
        case .machine, .cable: return StackLoad.caption(value, unit)
        case .kettlebell: return "\(Fmt.number(unit.fromKg(value))) \(u) bell"
        case .weighted: return value > 0.001 ? "+\(Fmt.number(unit.fromKg(value))) \(u) on the belt" : "Bodyweight"
        case .assisted: return value > 0.001 ? "\u{2212}\(Fmt.number(unit.fromKg(value))) \(u) assist" : "No assist"
        case .reps, .duration, .distance: return nil
        }
    }
}

/// Reorder the exercises of the live workout (from the header's ⋯ menu).
struct ReorderExercisesSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.active?.exercises ?? []) { e in
                    let done = e.sets.filter(\.done).count
                    HStack {
                        Text(e.name).font(.text(16, .semibold)).foregroundStyle(Color.tallyInk)
                        Spacer()
                        Text("\(done)/\(e.sets.count)")
                            .font(.text(14).monospacedDigit())
                            .foregroundStyle(Color.tallyMuted)
                    }
                    .listRowBackground(Color.clear)
                }
                .onMove { from, to in store.active?.exercises.move(fromOffsets: from, toOffset: to) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.font(.text(16, .semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground { DialBackground() }
    }
}
