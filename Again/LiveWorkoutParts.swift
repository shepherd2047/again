import SwiftUI
import UIKit

// Small pieces of the live workout screen (WorkoutView): caps labels, the small load drawing in the
// set editor, and the reorder sheet.

extension Workout {
    /// Sets planned in the workout, logged or not.
    var plannedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    /// What Finish saves: logged sets only, no empty exercises, ended now.
    func finishedCopy(at end: Date) -> Workout {
        var w = self
        for i in w.exercises.indices { w.exercises[i].sets.removeAll { !$0.done } }
        w.exercises.removeAll { $0.sets.isEmpty }
        w.end = end
        return w
    }

    /// Sets logged so far.
    var loggedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }

    /// True once every planned set is logged (and there is at least one).
    var allSetsLogged: Bool { plannedSetCount > 0 && loggedSetCount == plannedSetCount }

    /// Something is logged and nothing is left to do; the rest, if any, was skipped.
    var nothingLeft: Bool { loggedSetCount > 0 && !exercises.contains { $0.sets.contains(where: \.isToDo) } }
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
