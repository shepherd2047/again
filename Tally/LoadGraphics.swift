import SwiftUI
import UIKit

// The load drawing beside the value in the live hero row: barbell sleeve, dumbbell, machine /
// cable weight stack, kettlebell, dip belt, assistance stack, and for unloaded work rep ticks, a
// time ring or a distance track. All are drawn in a 150 × 100 design box with a sub 12 caption and
// recompute as the value changes. Last time's value is a faint outline behind, drawn again as a
// thin dashed line over today's drawing wherever that would hide it (or a marked notch, ring,
// flag); crossing it in the good direction plays one light haptic and briefly lights the ghost
// in the accent. See design/dial-style.md (W3) for the barbell values.

struct LoadGraphic: View {
    enum Kind { case barbell, dumbbell, machine, cable, kettlebell, weighted, assisted, reps, duration, distance }

    let kind: Kind
    /// The shown value: kg for loads (added kg for weighted, assistance for assisted), reps,
    /// seconds or metres.
    let value: Double
    /// Last time's value in the same unit, if any.
    let last: Double?
    let unit: WeightUnit
    @State private var flash = false

    /// Which drawing an exercise gets; nil hides it.
    static func kind(equipment: Equipment?, type: LogType) -> Kind? {
        switch type {
        case .weightedBodyweight: return .weighted
        case .assistedBodyweight: return .assisted
        case .reps: return .reps
        case .duration: return .duration
        case .distanceDuration: return .distance
        case .weightReps:
            switch equipment {
            case .barbell?: return .barbell
            case .dumbbell?: return .dumbbell
            case .machine?: return .machine
            case .cable?: return .cable
            case .kettlebell?: return .kettlebell
            default: return nil
            }
        }
    }

    /// Assistance: less is better, so the cue fires when the value drops below last time.
    private var lowerIsBetter: Bool { kind == .assisted }

    private var caption: String? {
        let u = unit.rawValue
        switch kind {
        case .barbell: return BarbellLoad.perSide(value, unit).map(BarbellLoad.caption)
        case .dumbbell: return "\(Fmt.number(unit.fromKg(value))) \(u) each"
        case .machine, .cable: return StackLoad.caption(value, unit)
        case .kettlebell: return "\(Fmt.number(unit.fromKg(value))) \(u)"
        case .weighted: return value > 0.001 ? "+\(Fmt.number(unit.fromKg(value))) \(u)" : "Bodyweight"
        case .assisted: return value > 0.001 ? "\u{2212}\(Fmt.number(unit.fromKg(value))) \(u) assist" : "No assist"
        // Unloaded work: the line under the numeral says "Last time ..." until today beats it;
        // from then on it says by how much, and this caption carries last time instead.
        case .reps:
            let n = Int(value.rounded())
            if let last, value > last + 0.001 { return "Last time \(Int(last.rounded()))" }
            return "\(n) \(n == 1 ? "rep" : "reps")"
        case .duration:
            if let last, value > last + 0.001 { return "Last time \(Fmt.clock(last))" }
            return Fmt.clock(value)
        case .distance:
            if let last, value > last + 0.001 {
                return "Last time \(DistanceLoad.text(last, unit)) \(unit.distanceLabel)"
            }
            return "\(DistanceLoad.text(value, unit)) \(unit.distanceLabel)"
        }
    }

    var body: some View {
        if let caption {
            VStack(spacing: 4) {
                drawing
                    .frame(width: 150, height: 100)
                Text(caption)
                    .font(.text(12, .medium).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 156)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption)
            .onChange(of: value) { old, new in
                // Once per crossing of last time, in the good direction; never on every step.
                guard let l = last else { return }
                let crossed = lowerIsBetter ? (old >= l - 0.001 && new < l - 0.001)
                                            : (old <= l + 0.001 && new > l + 0.001)
                guard crossed else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeOut(duration: 0.15)) { flash = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    withAnimation(.easeInOut(duration: 0.5)) { flash = false }
                }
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
        case .duration: DurationRingDrawing(seconds: value, last: last, flash: flash)
        case .distance: DistanceTrackDrawing(metres: value, lastMetres: last, unit: unit, flash: flash)
        }
    }
}

// MARK: Shared parts

enum PlateFinish { case red, blue, yellow, green, white, steel }

struct PlateSpec {
    let weight: Double
    let width: CGFloat
    let height: CGFloat
    let finish: PlateFinish
}

/// A plate placed in the 150 × 100 box (top-left corner).
struct PlacedPlate: Identifiable {
    let id: String
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat
    let finish: PlateFinish
}

enum LoadPalette {
    static func c(_ hex: UInt32) -> Color { Color(UIColor(hex: hex)) }

    static let steel = LinearGradient(stops: [.init(color: c(0x8E8D8B), location: 0),
                                              .init(color: c(0xE9E7E4), location: 0.45),
                                              .init(color: c(0x5E5D5B), location: 1)],
                                      startPoint: .top, endPoint: .bottom)
    static let steelMid = c(0x8E8D8B)

    static func plate(_ f: PlateFinish, dark: Bool) -> LinearGradient {
        let (a, b): (Color, Color) = switch f {
        case .red: (c(0xFF5A3A), c(0xC21F12))
        case .blue: (c(0x4C8EFF), c(0x1C4CB4))
        case .yellow: (c(0xFFD84D), c(0xC9951A))
        case .green: (c(0x4FD071), c(0x1E8A3D))
        case .white: (c(0xFFFFFF), c(0xCFCAC3))
        case .steel: dark ? (c(0xF4F2EF), c(0xA9A6A2)) : (c(0x4A4541), c(0x1F1C1A))
        }
        return LinearGradient(colors: [a, b], startPoint: .leading, endPoint: .trailing)
    }

    static func shadow(dark: Bool) -> Color {
        dark ? Color.black.opacity(0.55) : Color(UIColor(hex: 0x3C280A, alpha: 0.28))
    }
}

/// A plate seen edge-on: left-to-right gradient and a thin highlight stripe.
struct PlateView: View {
    let finish: PlateFinish
    let width: CGFloat
    let height: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: min(3.5, width / 2), style: .continuous)
            .fill(LoadPalette.plate(finish, dark: scheme == .dark))
            .overlay(alignment: .leading) {
                if width >= 5 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.28))
                        .frame(width: min(2, width * 0.2), height: max(0, height - 6))
                        .padding(.leading, min(1.5, width * 0.15))
                }
            }
            .frame(width: width, height: height)
    }
}

/// A steel part (shaft, sleeve, collar) with the vertical steel gradient.
struct SteelPart: View {
    let width: CGFloat
    let height: CGFloat
    var radius: CGFloat = 2

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(LoadPalette.steel)
            .frame(width: width, height: height)
    }
}

/// Last time's plates as outlines.
struct GhostPlates: View {
    let plates: [PlacedPlate]
    let color: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            ForEach(plates) { p in
                RoundedRectangle(cornerRadius: min(3.5, p.w / 2), style: .continuous)
                    .strokeBorder(color, lineWidth: 1)
                    .frame(width: p.w, height: p.h)
                    .offset(x: p.x, y: p.y)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Last time's outline drawn over today's drawing, for the parts today's drawing would hide:
/// a thin dark line carrying light dashes, so it reads on a plate of any colour. No glow.
/// Mask it with today's drawing; outside it the faint outline behind is already visible.
/// Kept sparse: only last time's plates that differ from today's, plus its outermost plate.
struct GhostOnTop: View {
    let path: Path

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            path.stroke(Color.black.opacity(0.42), lineWidth: 1)
            path.stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [2, 2.5]))
        }
        .allowsHitTesting(false)
    }

    /// The plates of last time worth marking on top of today's: those that sit where today has
    /// no identical plate, and the outermost one (two for a dumbbell, one per end), which shows
    /// where last time's load ended even when today's simply adds to it.
    static func marked(_ ghost: [PlacedPlate], over now: [PlacedPlate], ends: Int = 1) -> [PlacedPlate] {
        func same(_ a: PlacedPlate, _ b: PlacedPlate) -> Bool {
            abs(a.x - b.x) < 0.01 && abs(a.y - b.y) < 0.01 && abs(a.w - b.w) < 0.01 && abs(a.h - b.h) < 0.01
        }
        return ghost.enumerated().filter { e in
            e.offset >= ghost.count - ends || !now.contains { same(e.element, $0) }
        }.map { $0.element }
    }

    /// The outlines of placed plates, half a point inside their edges.
    static func plates(_ plates: [PlacedPlate], round: Bool = false) -> Path {
        Path { p in
            for q in plates {
                let r = CGRect(x: q.x, y: q.y, width: q.w, height: q.h).insetBy(dx: 0.5, dy: 0.5)
                if round { p.addEllipse(in: r) }
                else { p.addRoundedRect(in: r, cornerSize: CGSize(width: min(3, r.width / 2), height: min(3, r.width / 2))) }
            }
        }
    }
}

/// Whether today's value differs from last time's (the on-top ghost is hidden when they match,
/// which is how every set starts).
private func differs(_ a: Double, _ b: Double?) -> Bool {
    guard let b else { return false }
    return abs(a - b) > 0.001
}

private let loadSpring = Animation.spring(response: 0.32, dampingFraction: 0.72)

// MARK: Barbell

enum BarbellLoad {
    /// TODO: make the bar weight a setting (design/dial-style.md W3: "bar weight from Settings").
    static func barWeight(_ unit: WeightUnit) -> Double { unit == .kg ? 20 : 45 }

    static let kgPlates: [PlateSpec] = [
        PlateSpec(weight: 25, width: 22, height: 98, finish: .red),
        PlateSpec(weight: 20, width: 20, height: 90, finish: .blue),
        PlateSpec(weight: 15, width: 18, height: 80, finish: .yellow),
        PlateSpec(weight: 10, width: 16, height: 66, finish: .green),
        PlateSpec(weight: 5, width: 12, height: 50, finish: .white),
        PlateSpec(weight: 2.5, width: 9, height: 38, finish: .steel),
        PlateSpec(weight: 1.25, width: 7, height: 30, finish: .steel),
        PlateSpec(weight: 0.5, width: 5, height: 24, finish: .steel),
    ]

    static let lbPlates: [PlateSpec] = [
        PlateSpec(weight: 45, width: 22, height: 98, finish: .blue),
        PlateSpec(weight: 35, width: 18, height: 82, finish: .yellow),
        PlateSpec(weight: 25, width: 16, height: 66, finish: .green),
        PlateSpec(weight: 10, width: 11, height: 46, finish: .white),
        PlateSpec(weight: 5, width: 9, height: 38, finish: .steel),
        PlateSpec(weight: 2.5, width: 7, height: 30, finish: .steel),
        PlateSpec(weight: 1.25, width: 5, height: 24, finish: .steel),
    ]

    /// Plates for one side, heaviest first. Nil when the weight is below the bar.
    static func perSide(_ totalKg: Double, _ unit: WeightUnit) -> [PlateSpec]? {
        var side = (unit.fromKg(totalKg) - barWeight(unit)) / 2
        guard side > -0.001 else { return nil }
        var out: [PlateSpec] = []
        for p in (unit == .kg ? kgPlates : lbPlates) {
            while side >= p.weight - 0.001, out.count < 16 {
                out.append(p)
                side -= p.weight
            }
        }
        return out
    }

    /// "25 + 10 + 2.5 per side"; repeats are grouped ("2 × 25 + 5 per side").
    static func caption(_ plates: [PlateSpec]) -> String {
        guard !plates.isEmpty else { return "Empty bar" }
        return groupedList(plates.map(\.weight)) + " per side"
    }

    /// Plates on the sleeve from x = 56, squeezed if a heavy load would run off; then the collar.
    static func layout(_ plates: [PlateSpec]) -> (plates: [PlacedPlate], collarX: CGFloat, collarWidth: CGFloat) {
        // The sleeve ends at x = 149: plates get 79 pt, the collar always keeps its 12.
        let gap: CGFloat = 3
        let need = plates.reduce(CGFloat(0)) { $0 + $1.width + gap }
        let squeeze = min(1, 79 / max(need, 1))
        var x: CGFloat = 56
        var out: [PlacedPlate] = []
        for (i, p) in plates.enumerated() {
            let w = p.width * squeeze
            out.append(PlacedPlate(id: "\(i)-\(p.weight)", x: x, y: 50 - p.height / 2, w: w, h: p.height, finish: p.finish))
            x += w + gap * squeeze
        }
        return (out, x, 12)
    }
}

/// "25 + 10 + 2.5", with repeats grouped: "2 × 25 + 5".
func groupedList(_ weights: [Double]) -> String {
    var parts: [String] = []
    var i = 0
    while i < weights.count {
        var n = 1
        while i + n < weights.count, weights[i + n] == weights[i] { n += 1 }
        let w = Fmt.number(weights[i])
        parts.append(n > 1 ? "\(n) × \(w)" : w)
        i += n
    }
    return parts.joined(separator: " + ")
}

/// Side view of one sleeve of the bar (values from design/mockups/gen3.py).
struct BarbellDrawing: View {
    let totalKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let flash: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let now = BarbellLoad.layout(BarbellLoad.perSide(totalKg, unit) ?? [])
        let ghost = lastKg.flatMap { BarbellLoad.perSide($0, unit) }.map { BarbellLoad.layout($0).plates } ?? []
        let solid = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            Rectangle()
                .fill(LinearGradient(colors: [LoadPalette.steelMid.opacity(0), LoadPalette.steelMid],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 44, height: 7)
                .offset(x: 0, y: 46.5)
            SteelPart(width: 9, height: 20).offset(x: 44, y: 40)
            SteelPart(width: 96, height: 12).offset(x: 53, y: 44)
            ForEach(now.plates) { p in
                PlateView(finish: p.finish, width: p.w, height: p.h)
                    .offset(x: p.x, y: p.y)
                    .transition(.asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
            }
            SteelPart(width: now.collarWidth, height: 26, radius: 3).offset(x: now.collarX, y: 37)
        }
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            GhostPlates(plates: ghost, color: Color.tallyMuted.opacity(0.55))
            solid
                .compositingGroup()
                .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: scheme == .dark ? 7 : 6, y: 8)
            if differs(totalKg, lastKg) {
                GhostOnTop(path: GhostOnTop.plates(GhostOnTop.marked(ghost, over: now.plates))).mask { solid }
            }
            GhostPlates(plates: ghost, color: Color.tallyAccent).opacity(flash ? 1 : 0)
        }
        .animation(loadSpring, value: totalKg)
    }
}

// MARK: Dumbbell

enum DumbbellLoad {
    /// Weight of an empty adjustable handle. TODO: make it a setting.
    static func handle(_ unit: WeightUnit) -> Double { unit == .kg ? 2 : 5 }

    static let kgPlates: [PlateSpec] = [
        PlateSpec(weight: 5, width: 9, height: 70, finish: .white),
        PlateSpec(weight: 2.5, width: 7, height: 56, finish: .steel),
        PlateSpec(weight: 2, width: 6.5, height: 50, finish: .steel),
        PlateSpec(weight: 1.25, width: 6, height: 44, finish: .steel),
        PlateSpec(weight: 0.5, width: 4, height: 34, finish: .steel),
    ]

    static let lbPlates: [PlateSpec] = [
        PlateSpec(weight: 10, width: 9, height: 70, finish: .white),
        PlateSpec(weight: 5, width: 7, height: 56, finish: .steel),
        PlateSpec(weight: 2.5, width: 6, height: 46, finish: .steel),
        PlateSpec(weight: 1.25, width: 4, height: 36, finish: .steel),
    ]

    /// Plates for one end, heaviest first (innermost): the load nearest to the weight,
    /// then the fewest plates.
    static func perSide(_ totalKg: Double, _ unit: WeightUnit) -> [PlateSpec] {
        let specs = unit == .kg ? kgPlates : lbPlates
        let q = 0.25
        let target = max(0, (unit.fromKg(totalKg) - handle(unit)) / 2)
        let goal = min(Int((target / q).rounded()), 2000)
        let sizes = specs.map { Int(($0.weight / q).rounded()) }
        let limit = goal + (sizes.max() ?? 0)
        var fewest = [Int](repeating: Int.max, count: limit + 1)
        var pick = [Int](repeating: -1, count: limit + 1)
        fewest[0] = 0
        if limit > 0 {
            for a in 1...limit {
                for (i, s) in sizes.enumerated() where s <= a && fewest[a - s] != Int.max && fewest[a - s] + 1 < fewest[a] {
                    fewest[a] = fewest[a - s] + 1
                    pick[a] = i
                }
            }
        }
        var chosen = 0
        for a in 0...limit where fewest[a] != Int.max {
            let d = abs(a - goal), best = abs(chosen - goal)
            if d < best || (d == best && fewest[a] < fewest[chosen]) { chosen = a }
        }
        var out: [PlateSpec] = []
        var a = chosen
        while a > 0, pick[a] >= 0 {
            out.append(specs[pick[a]])
            a -= sizes[pick[a]]
        }
        return out.sorted { $0.weight > $1.weight }
    }

    /// Right-end plates from x = 98.5 outward, mirrored on the left; then the nut on each end.
    static func layout(_ plates: [PlateSpec]) -> (plates: [PlacedPlate], nutX: CGFloat) {
        let gap: CGFloat = 1.5
        let need = plates.reduce(CGFloat(0)) { $0 + $1.width + gap }
        let squeeze = min(1, 34 / max(need, 1))
        var x: CGFloat = 98.5
        var out: [PlacedPlate] = []
        for (i, p) in plates.enumerated() {
            let w = p.width * squeeze
            let y = 50 - p.height / 2
            out.append(PlacedPlate(id: "r\(i)-\(p.weight)", x: x, y: y, w: w, h: p.height, finish: p.finish))
            out.append(PlacedPlate(id: "l\(i)-\(p.weight)", x: 150 - x - w, y: y, w: w, h: p.height, finish: p.finish))
            x += w + gap * squeeze
        }
        return (out, x)
    }
}

/// One adjustable dumbbell from the side: handle in the middle, plates on both ends.
struct DumbbellDrawing: View {
    let totalKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let flash: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let now = DumbbellLoad.layout(DumbbellLoad.perSide(totalKg, unit))
        let ghost = lastKg.map { DumbbellLoad.layout(DumbbellLoad.perSide($0, unit)).plates } ?? []
        let solid = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            SteelPart(width: 134, height: 6, radius: 3).offset(x: 8, y: 47)
            SteelPart(width: 34, height: 11, radius: 3).offset(x: 58, y: 44.5)
            SteelPart(width: 5, height: 24).offset(x: 53, y: 38)
            SteelPart(width: 5, height: 24).offset(x: 92, y: 38)
            ForEach(now.plates) { p in
                PlateView(finish: p.finish, width: p.w, height: p.h)
                    .offset(x: p.x, y: p.y)
                    .transition(.asymmetric(insertion: .offset(x: p.id.hasPrefix("r") ? 16 : -16).combined(with: .opacity),
                                            removal: .opacity))
            }
            SteelPart(width: 5, height: 16, radius: 1.5).offset(x: now.nutX, y: 42)
            SteelPart(width: 5, height: 16, radius: 1.5).offset(x: 150 - now.nutX - 5, y: 42)
        }
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            GhostPlates(plates: ghost, color: Color.tallyMuted.opacity(0.55))
            solid
                .compositingGroup()
                .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: scheme == .dark ? 7 : 6, y: 8)
            if differs(totalKg, lastKg) {
                GhostOnTop(path: GhostOnTop.plates(GhostOnTop.marked(ghost, over: now.plates, ends: 2))).mask { solid }
            }
            GhostPlates(plates: ghost, color: Color.tallyAccent).opacity(flash ? 1 : 0)
        }
        .animation(loadSpring, value: totalKg)
    }
}

// MARK: Weight stack (machine, cable)

enum StackLoad {
    /// Weight per plate in the stack. TODO: per-machine setting.
    static func step(_ unit: WeightUnit) -> Double { unit == .kg ? 5 : 10 }

    /// Plates lifted by the pin (counted from the top).
    static func pin(_ totalKg: Double, _ unit: WeightUnit) -> Int {
        max(0, Int(((unit.fromKg(totalKg) + 0.001) / step(unit)).rounded(.down)))
    }

    /// "Pin at 70 kg", "Pin at 70 kg + 2.5" when the weight is between plates.
    static func caption(_ totalKg: Double, _ unit: WeightUnit) -> String {
        let value = unit.fromKg(totalKg)
        let p = pin(totalKg, unit)
        let pinned = Double(p) * step(unit)
        let extra = value - pinned
        if p == 0 { return value > 0.001 ? "\(Fmt.number(value)) \(unit.rawValue)" : "No plates" }
        let base = "Pin at \(Fmt.number(pinned)) \(unit.rawValue)"
        return extra > 0.01 ? "\(base) + \(Fmt.number(extra))" : base
    }

    /// First plate number shown, so the pin stays in view with a few plates under it, and last
    /// time's plate too when both fit.
    static func windowStart(pin: Int, last: Int?, visible: Int) -> Int {
        let start = pin <= visible - 3 ? 1 : pin - (visible - 4)
        if let last, last > 0, last < start, pin - last <= visible - 3 { return max(1, last - 1) }
        return start
    }
}

/// A selectorized weight stack in its frame. Plates down to the pin are lifted and drawn as
/// raised surfaces (cream in dark, white in light), the rest sit recessed like wells. The cable
/// variant adds a pulley and cable on top. Also used for assisted machines (the stack is the
/// assistance). Last time's pin is a small notch on the left rod with "last"; when that plate is
/// out of view the mark sits at the top or bottom edge and points that way.
struct StackDrawing: View {
    let totalKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let flash: Bool
    let cable: Bool
    @Environment(\.colorScheme) private var scheme

    private var visible: Int { cable ? 9 : 11 }
    private var headTop: CGFloat { cable ? 24 : 4 }
    private var pitch: CGFloat { 7.5 }
    private var plateHeight: CGFloat { 5.5 }
    private var lift: CGFloat { 3 }

    private func plateY(_ n: Int, start: Int, pin: Int) -> CGFloat {
        headTop + 9 + CGFloat(n - start) * pitch - (n <= pin ? lift : 0)
    }

    var body: some View {
        let pin = StackLoad.pin(totalKg, unit)
        let lastPin = lastKg.map { StackLoad.pin($0, unit) }
        let start = StackLoad.windowStart(pin: pin, last: lastPin, visible: visible)
        let range = start..<(start + visible)
        let dark = scheme == .dark
        // Lifted = raised / knob surface, resting = recessed well, in both modes.
        let lit = LinearGradient(colors: dark ? [LoadPalette.c(0xF4F2EF), LoadPalette.c(0xBDB8B1)]
                                              : [LoadPalette.c(0xFFFFFF), LoadPalette.c(0xF1EEE8)],
                                 startPoint: .top, endPoint: .bottom)
        let dim = LinearGradient(colors: dark ? [LoadPalette.c(0x2E2A27), LoadPalette.c(0x1E1C1A)]
                                              : [LoadPalette.c(0xD5CDC0), LoadPalette.c(0xE2DBCF)],
                                 startPoint: .top, endPoint: .bottom)
        let litEdge = dark ? Color.clear : Color(UIColor(hex: 0x1A1715, alpha: 0.18))
        let dimEdge = dark ? Color.white.opacity(0.06) : Color(UIColor(hex: 0x1A1715, alpha: 0.07))
        let headY = headTop - (pin > 0 ? lift : 0)
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: 150, height: 100)
                // Guide rods.
                SteelPart(width: 3, height: 100 - headTop + 2, radius: 1.5).offset(x: 34, y: headTop - 2)
                SteelPart(width: 3, height: 100 - headTop + 2, radius: 1.5).offset(x: 113, y: headTop - 2)
                if cable {
                    Path { p in
                        p.move(to: CGPoint(x: 75, y: headY + 1))
                        p.addLine(to: CGPoint(x: 75, y: 11))
                        p.move(to: CGPoint(x: 75, y: 1.5))
                        p.addLine(to: CGPoint(x: 10, y: 1.5))
                    }
                    .stroke(Color.tallyMuted, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    Circle().fill(LoadPalette.steel).frame(width: 20, height: 20).offset(x: 65, y: 1)
                    Circle().fill(LoadPalette.c(0x3A3633)).frame(width: 6, height: 6).offset(x: 72, y: 8)
                    SteelPart(width: 6, height: 6, radius: 3).offset(x: 5, y: -1.5)
                }
                // Selector rod down to the pin plate.
                if pin > 0 {
                    let bottom = plateY(min(pin, start + visible - 1), start: start, pin: pin) + plateHeight
                    Rectangle().fill(LoadPalette.c(0x5E5D5B))
                        .frame(width: 3, height: max(0, bottom - headY))
                        .offset(x: 73.5, y: headY)
                }
                // Head plate.
                SteelPart(width: 72, height: 7, radius: 2).offset(x: 39, y: headY)
                ForEach(Array(range), id: \.self) { n in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(n <= pin ? lit : dim)
                        .overlay(RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .strokeBorder(n <= pin ? litEdge : dimEdge, lineWidth: 0.75))
                        .frame(width: 68, height: plateHeight)
                        .offset(x: 41, y: plateY(n, start: start, pin: pin))
                        .transition(.opacity)
                }
                // Selector pin, the one accent.
                if pin > 0, range.contains(pin) {
                    let y = plateY(pin, start: start, pin: pin) + plateHeight / 2
                    Capsule().fill(Color.tallyAccent).frame(width: 12, height: 2.5).offset(x: 104, y: y - 1.25)
                    Circle().fill(Color.tallyAccent).frame(width: 7, height: 7).offset(x: 114, y: y - 3.5)
                }
            }
            .compositingGroup()
            .shadow(color: LoadPalette.shadow(dark: dark), radius: 5, y: 5)
            // Last time's pin: a notch on the left rod pointing at that plate, with "last".
            if let lastPin, lastPin > 0 {
                let shown = min(max(lastPin, start), start + visible - 1)
                let y = plateY(shown, start: start, pin: pin) + plateHeight / 2
                let mark = flash ? Color.tallyAccent : Color.tallyMuted
                Path { p in
                    if lastPin < start {
                        // Above the window: points up.
                        p.move(to: CGPoint(x: 30.5, y: y + 3))
                        p.addLine(to: CGPoint(x: 34.5, y: y - 4))
                        p.addLine(to: CGPoint(x: 38.5, y: y + 3))
                    } else if lastPin > shown {
                        // Below the window: points down.
                        p.move(to: CGPoint(x: 30.5, y: y - 3))
                        p.addLine(to: CGPoint(x: 34.5, y: y + 4))
                        p.addLine(to: CGPoint(x: 38.5, y: y - 3))
                    } else {
                        p.move(to: CGPoint(x: 31, y: y - 3.5))
                        p.addLine(to: CGPoint(x: 39.5, y: y))
                        p.addLine(to: CGPoint(x: 31, y: y + 3.5))
                    }
                    p.closeSubpath()
                }
                .fill(mark)
                Text("last")
                    .font(.text(9, .semibold))
                    .foregroundStyle(mark)
                    .fixedSize()
                    .frame(width: 28, height: 12, alignment: .trailing)
                    .offset(x: 0, y: y - 6.5)
            }
        }
        .animation(loadSpring, value: totalKg)
    }
}

// MARK: Kettlebell

enum KettlebellLoad {
    /// Competition kettlebell colour code (kg, light and dark end of the paint gradient): the
    /// scheme most makers of competition bells use (pink 8, blue 12, yellow 16, purple 20,
    /// green 24, orange 28, red 32, grey 36, white 40, silver 44, gold 48). Federations differ at
    /// the light end (WKSF lists 8 blue, 12 brown), so this is a convention, not a rule.
    static let bells: [(kg: Double, light: UInt32, dark: UInt32)] = [
        (8, 0xF3A6C2, 0xC65A82),   // pink
        (12, 0x4C8EFF, 0x1C4CB4),  // blue
        (16, 0xFFD84D, 0xC9951A),  // yellow
        (20, 0xA67CDF, 0x5E3796),  // purple
        (24, 0x4FD071, 0x1E8A3D),  // green
        (28, 0xFF9D47, 0xC65F12),  // orange
        (32, 0xFF5A3A, 0xC21F12),  // red
        (36, 0xB5B1AB, 0x6D6964),  // grey
        (40, 0xFFFFFF, 0xCFCAC3),  // white
        (44, 0xEDEBE8, 0x8E8D8B),  // silver
        (48, 0xF2CF66, 0xA9811E),  // gold
    ]

    /// Paint of the standard bell nearest to this weight, which also covers lb bells (35 lb is
    /// the yellow 16 kg, 53 lb the green 24 kg). A weight halfway between two bells (10, 14,
    /// 18 kg ...) takes the lighter one; below 8 kg is pink, above 48 kg gold.
    static func paint(_ kg: Double) -> (light: Color, dark: Color) {
        var b = bells[0]
        for bell in bells where abs(bell.kg - kg) < abs(b.kg - kg) - 0.01 { b = bell }
        return (LoadPalette.c(b.light), LoadPalette.c(b.dark))
    }

    static let maxDiameter: CGFloat = 70

    /// Body diameter: grows with the cube root of the weight, 48 kg fills the box.
    static func diameter(_ kg: Double) -> CGFloat {
        min(maxDiameter, max(36, maxDiameter * CGFloat(cbrt(max(kg, 1) / 48))))
    }

    /// Body (a ball with a flat base) and handle, standing on y = 97, centred at x = 75.
    static func paths(diameter d: CGFloat) -> (body: Path, handle: Path, center: CGPoint, handleTop: CGFloat) {
        let cx: CGFloat = 75, bottom: CGFloat = 97
        let cy = bottom - d * 0.43
        let ball = Path(ellipseIn: CGRect(x: cx - d / 2, y: cy - d / 2, width: d, height: d))
        let body = ball.intersection(Path(CGRect(x: 0, y: -50, width: 150, height: bottom + 50)))
        let hw = d * 0.74, t = d * 0.12
        let top = cy - d * 0.92
        let outer = CGRect(x: cx - hw / 2, y: top, width: hw, height: d * 0.84)
        let inner = outer.insetBy(dx: t, dy: t)
        let r = hw * 0.42
        let handle = Path(roundedRect: outer, cornerRadius: r, style: .continuous)
            .subtracting(Path(roundedRect: inner, cornerRadius: max(1, r - t), style: .continuous))
        return (body, handle, CGPoint(x: cx, y: cy), top)
    }
}

/// One kettlebell standing, sized and painted by weight. Last time's bell is an outline behind,
/// and a dashed one on the bell when today's is bigger.
struct KettlebellDrawing: View {
    let kg: Double
    let lastKg: Double?
    let flash: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Drawn at full size and scaled from the base, so a change of weight animates smoothly.
        let full = KettlebellLoad.paths(diameter: KettlebellLoad.maxDiameter)
        let scale = KettlebellLoad.diameter(kg) / KettlebellLoad.maxDiameter
        let paint = KettlebellLoad.paint(kg)
        let d = KettlebellLoad.maxDiameter
        let ghostParts = lastKg.map { KettlebellLoad.paths(diameter: KettlebellLoad.diameter($0)) }
        let ghost: Path? = ghostParts.map { $0.body.union($0.handle) }
        let solid = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            full.handle.fill(LinearGradient(colors: [paint.light, paint.dark],
                                            startPoint: UnitPoint(x: 0.5, y: full.handleTop / 100),
                                            endPoint: UnitPoint(x: 0.5, y: full.center.y / 100)))
            full.body.fill(RadialGradient(colors: [paint.light, paint.dark],
                                          center: UnitPoint(x: (full.center.x - d * 0.2) / 150,
                                                            y: (full.center.y - d * 0.22) / 100),
                                          startRadius: 0, endRadius: d * 0.82))
            // A thin highlight along the upper left of the ball.
            Path { p in
                p.addArc(center: full.center, radius: d / 2 - 3.5,
                         startAngle: .degrees(200), endAngle: .degrees(250), clockwise: false)
            }
            .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .scaleEffect(scale, anchor: UnitPoint(x: 0.5, y: 0.97))
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            if let ghost { ghost.stroke(Color.tallyMuted.opacity(0.55), lineWidth: 1) }
            solid
                .compositingGroup()
                .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: scheme == .dark ? 7 : 6, y: 6)
            // On the bell itself only last time's ball: the two handles nearly coincide.
            if let ghostParts, differs(kg, lastKg) {
                GhostOnTop(path: ghostParts.body).mask { solid }
            }
            if let ghost { ghost.stroke(Color.tallyAccent, lineWidth: 1.5).opacity(flash ? 1 : 0) }
        }
        .animation(loadSpring, value: kg)
    }
}

// MARK: Weighted bodyweight (dip belt)

enum BeltLoad {
    /// Plates hung on the belt for the added weight, heaviest first (fewest plates).
    static func plates(_ kg: Double, _ unit: WeightUnit) -> [PlateSpec] {
        var left = unit.fromKg(kg)
        var out: [PlateSpec] = []
        for p in (unit == .kg ? BarbellLoad.kgPlates : BarbellLoad.lbPlates) {
            while left >= p.weight - 0.001, out.count < 6 {
                out.append(p)
                left -= p.weight
            }
        }
        return out
    }

    /// Face diameter of a plate seen from the front.
    static func diameter(_ p: PlateSpec) -> CGFloat { p.height * 0.6 }

    /// Plate faces hanging from the chain: the front (lightest) plate centred, heavier ones
    /// behind it, each a little up and to the right so stacked edges show.
    static func layout(_ plates: [PlateSpec]) -> [PlacedPlate] {
        let n = plates.count
        // Centre of the front plate, so that no plate hangs below y = 97.
        let reach: [CGFloat] = plates.enumerated().map { e -> CGFloat in
            diameter(e.element) / 2 - CGFloat(n - 1 - e.offset) * 1.5
        }
        let cy: CGFloat = 97 - (reach.max() ?? 0)
        return plates.enumerated().map { e -> PlacedPlate in
            let i = e.offset, p = e.element
            let depth = CGFloat(n - 1 - i)
            let d = diameter(p)
            return PlacedPlate(id: "\(i)-\(p.weight)", x: 75 + depth * 3 - d / 2,
                               y: cy - depth * 1.5 - d / 2, w: d, h: d, finish: p.finish)
        }
    }
}

/// A dip belt with a chain and the added plates hanging from it, seen from the front.
struct BeltDrawing: View {
    let kg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let flash: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let now = BeltLoad.layout(BeltLoad.plates(kg, unit))
        let ghost = lastKg.map { BeltLoad.layout(BeltLoad.plates($0, unit)) } ?? []
        let dark = scheme == .dark
        // The chain ends at the front plate's hole, or hangs free with nothing on it.
        let chainEnd = now.last.map { $0.y + $0.h / 2 } ?? 72
        let solid = ZStack(alignment: .topLeading) {
                Color.clear.frame(width: 150, height: 100)
                // Belt: a leather strap curving round the waist, with a stitch line.
                let strap = Path { p in
                    p.move(to: CGPoint(x: 12, y: 5))
                    p.addQuadCurve(to: CGPoint(x: 138, y: 5), control: CGPoint(x: 75, y: 23))
                }
                strap.stroke(LinearGradient(colors: dark ? [LoadPalette.c(0x4A433E), LoadPalette.c(0x2C2724)]
                                                         : [LoadPalette.c(0x4A423C), LoadPalette.c(0x26211E)],
                                            startPoint: .top, endPoint: .bottom),
                             style: StrokeStyle(lineWidth: 10, lineCap: .round))
                strap.stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 0.8, dash: [2.5, 2]))
                // D-ring on the front of the belt.
                Circle().strokeBorder(LoadPalette.steel, lineWidth: 2).frame(width: 10, height: 10).offset(x: 70, y: 15)
                // Chain links, alternately face-on and edge-on.
                Path { p in
                    var y: CGFloat = 23
                    var face = true
                    while y < chainEnd - 2 {
                        if face { p.addEllipse(in: CGRect(x: 72.5, y: y, width: 5, height: 7.5)) }
                        y += 5.5
                        face.toggle()
                    }
                }
                .stroke(LoadPalette.steelMid, lineWidth: 1.4)
                Path { p in
                    var y: CGFloat = 23 + 5.5
                    while y < chainEnd - 2 {
                        p.addRoundedRect(in: CGRect(x: 74.2, y: y - 0.5, width: 1.6, height: 8.5), cornerSize: CGSize(width: 0.8, height: 0.8))
                        y += 11
                    }
                }
                .fill(LoadPalette.steelMid)
                ForEach(now) { p in
                    PlateFace(finish: p.finish, diameter: p.w)
                        .offset(x: p.x, y: p.y)
                        .transition(.asymmetric(insertion: .offset(y: -14).combined(with: .opacity), removal: .opacity))
                }
                // The last link passes through the front plate's hole.
                if now.last != nil {
                    Capsule().stroke(LoadPalette.steelMid, lineWidth: 1.4)
                        .frame(width: 5, height: 9)
                        .offset(x: 72.5, y: chainEnd - 8)
                }
        }
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            ForEach(ghost) { p in
                Circle().strokeBorder(Color.tallyMuted.opacity(0.55), lineWidth: 1)
                    .frame(width: p.w, height: p.h)
                    .offset(x: p.x, y: p.y)
            }
            solid
                .compositingGroup()
                .shadow(color: LoadPalette.shadow(dark: dark), radius: dark ? 7 : 6, y: 6)
            if differs(kg, lastKg) {
                GhostOnTop(path: GhostOnTop.plates(GhostOnTop.marked(ghost, over: now), round: true)).mask { solid }
            }
            ForEach(ghost) { p in
                Circle().strokeBorder(Color.tallyAccent, lineWidth: 1.5)
                    .frame(width: p.w, height: p.h)
                    .offset(x: p.x, y: p.y)
            }
            .opacity(flash ? 1 : 0)
        }
        .animation(loadSpring, value: kg)
    }
}

/// A plate seen face-on: painted face, a raised rim line and a steel hub with the hole.
struct PlateFace: View {
    let finish: PlateFinish
    let diameter: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hub = max(7, diameter * 0.26)
        ZStack {
            Circle().fill(LoadPalette.plate(finish, dark: scheme == .dark))
            Circle().strokeBorder(Color.black.opacity(0.14), lineWidth: 1)
                .frame(width: diameter * 0.78, height: diameter * 0.78)
            Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                .frame(width: diameter * 0.78 - 2, height: diameter * 0.78 - 2)
            Circle().fill(LoadPalette.steel).frame(width: hub, height: hub)
            Circle().fill(LoadPalette.c(0x1C1A18)).frame(width: hub * 0.42, height: hub * 0.42)
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: Reps

/// One small tick per rep, in rows of ten (a gap after five). Reps up to last time's count are
/// quiet, reps beyond it are ink and the newest of those is the accent; last time's count that
/// is not reached yet shows as outlined ghost ticks. Last time's final rep carries the same small
/// hollow ring the weight ruler uses for last time, so it reads at any count.
struct RepTicksDrawing: View {
    let reps: Int
    let last: Int?
    let flash: Bool

    private static let perRow = 10

    var body: some View {
        let total = min(100, max(reps, last ?? 0, 1))
        let rows = (total + Self.perRow - 1) / Self.perRow
        let rowPitch = min(26, 98 / CGFloat(rows))
        let tickH = rowPitch * 0.62
        let tickW: CGFloat = 3.5, pitchX: CGFloat = 12, groupGap: CGFloat = 6
        let rowWidth = CGFloat(Self.perRow - 1) * pitchX + groupGap + tickW
        let x0 = (150 - rowWidth) / 2
        // The block is centred with room for the ring under the bottom row.
        let top = (100 - (CGFloat(rows - 1) * rowPitch + tickH)) / 2 - (last != nil ? 2 : 0)
        func origin(_ i: Int) -> CGPoint {
            let c = i % Self.perRow
            return CGPoint(x: x0 + CGFloat(c) * pitchX + (c >= 5 ? groupGap : 0),
                           y: top + CGFloat(i / Self.perRow) * rowPitch)
        }
        let shape = RoundedRectangle(cornerRadius: 1.5, style: .continuous)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            ForEach(0..<total, id: \.self) { i in
                let o = origin(i)
                Group {
                    if i < reps {
                        shape.fill(tickColor(i))
                    } else {
                        shape.strokeBorder(Color.tallyMuted.opacity(0.55), lineWidth: 1)
                    }
                }
                .frame(width: tickW, height: tickH)
                .offset(x: o.x, y: o.y)
                .transition(.opacity)
            }
            if let last, last > 0, last <= total {
                let o = origin(last - 1)
                let ring = max(3, min(5, rowPitch - tickH - 2))
                Circle().strokeBorder(flash ? Color.tallyAccent : Color.tallyMuted, lineWidth: 1.2)
                    .frame(width: ring, height: ring)
                    .offset(x: o.x + tickW / 2 - ring / 2, y: o.y + tickH + 1.5)
            }
            if let last, last > 0 {
                ForEach(0..<min(last, total), id: \.self) { i in
                    let o = origin(i)
                    shape.strokeBorder(Color.tallyAccent, lineWidth: 1)
                        .frame(width: tickW + 2, height: tickH + 2)
                        .offset(x: o.x - 1, y: o.y - 1)
                }
                .opacity(flash ? 1 : 0)
            }
        }
        .animation(.easeOut(duration: 0.18), value: reps)
    }

    private func tickColor(_ i: Int) -> Color {
        guard let last else { return Color.tallyInk }
        if i < last { return Color.tallyMuted.opacity(0.8) }
        return i == reps - 1 ? Color.tallyAccent : Color.tallyInk
    }
}

// MARK: Duration

/// A ring that fills toward last time (outlined, with a notch where it ends) and keeps going
/// past it. A full lap is a little more than last time, so that sits about three quarters
/// round; past that the lap stretches. The notch cuts through today's arc, so last time stays
/// readable once today is longer.
struct DurationRingDrawing: View {
    let seconds: Double
    let last: Double?
    let flash: Bool

    private let center = CGPoint(x: 75, y: 50)
    private let radius: CGFloat = 36
    private let width: CGFloat = 6

    private func arc(_ from: Double, _ to: Double, r: CGFloat? = nil) -> Path {
        Path { p in
            p.addArc(center: center, radius: r ?? radius, startAngle: .degrees(-90 + 360 * from),
                     endAngle: .degrees(-90 + 360 * to), clockwise: false)
        }
    }

    private func point(_ f: Double, r: CGFloat) -> CGPoint {
        let a = (-90 + 360 * f) * .pi / 180
        return CGPoint(x: center.x + r * CGFloat(cos(a)), y: center.y + r * CGFloat(sin(a)))
    }

    var body: some View {
        let lap: Double = {
            if let last, last > 0 { return max(last * 4 / 3, seconds * 1.06) }
            return max(60, (seconds * 1.06 / 60).rounded(.up) * 60)
        }()
        let f = min(seconds / lap, 0.999)
        let bf = last.map { min($0 / lap, 0.999) }
        let beyond = last.map { seconds > $0 + 0.001 } ?? false
        let minutes = Int(lap / 60)
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            // Minute marks round the outside.
            if (2...20).contains(minutes) {
                Path { p in
                    for m in 0..<minutes {
                        let mf = Double(m) * 60 / lap
                        p.move(to: point(mf, r: radius + 7))
                        p.addLine(to: point(mf, r: radius + 10))
                    }
                }
                .stroke(Color.tallyTickMinor, lineWidth: 1.2)
            }
            // Recessed track.
            Circle()
                .stroke(LinearGradient(colors: [Dial.wellTop, Dial.wellBottom], startPoint: .top, endPoint: .bottom),
                        lineWidth: width + 3)
                .frame(width: radius * 2, height: radius * 2)
                .offset(x: center.x - radius, y: center.y - radius)
            if let bf {
                arc(0, bf).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
                    .stroke(Color.tallyMuted.opacity(0.55), lineWidth: 1)
            }
            if seconds > 0 {
                arc(0, f).stroke(Color.tallyInk, style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            if let bf {
                // A gap in today's arc at last time, then the notch itself.
                if beyond {
                    Path { p in
                        p.move(to: point(bf, r: radius - width / 2 - 0.5))
                        p.addLine(to: point(bf, r: radius + width / 2 + 0.5))
                    }
                    .stroke(Dial.wellTop, style: StrokeStyle(lineWidth: 5, lineCap: .butt))
                }
                Path { p in
                    p.move(to: point(bf, r: radius - width / 2 - 2))
                    p.addLine(to: point(bf, r: radius + width / 2 + 5))
                }
                .stroke(flash ? Color.tallyAccent : Color.tallyMuted, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                // The label sits inside the ring, where it cannot run out of the box or into the caption.
                let lp = point(bf, r: radius - width / 2 - 14)
                Text("last")
                    .font(.text(9, .semibold))
                    .foregroundStyle(flash ? Color.tallyAccent : Color.tallyMuted)
                    .fixedSize()
                    .frame(width: 30, height: 12)
                    .offset(x: lp.x - 15, y: lp.y - 6)
                arc(0, bf).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
                    .stroke(Color.tallyAccent, lineWidth: 1.5)
                    .opacity(flash ? 1 : 0)
            }
            if beyond {
                let e = point(f, r: radius)
                Circle().fill(Color.tallyAccent).frame(width: 5, height: 5).offset(x: e.x - 2.5, y: e.y - 2.5)
            }
        }
        .animation(loadSpring, value: seconds)
    }
}

// MARK: Distance

enum DistanceLoad {
    /// "5.2" (km or mi); whole numbers from 100 up.
    static func text(_ metres: Double, _ unit: WeightUnit) -> String {
        let v = unit.fromMetres(metres)
        return v >= 100 ? String(Int(v.rounded())) : String(format: "%.1f", v)
    }

    /// A round mark interval giving at most 12 marks over the scale.
    static func step(_ scale: Double) -> Double {
        for s in [0.1, 0.2, 0.25, 0.5, 1, 2, 2.5, 5, 10, 20, 25, 50, 100] where scale / s <= 12 { return s }
        return 200
    }
}

/// A short track with a small flag at last time's distance; the filled part is today's.
struct DistanceTrackDrawing: View {
    let metres: Double
    let lastMetres: Double?
    let unit: WeightUnit
    let flash: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let v = unit.fromMetres(metres)
        let l = lastMetres.map(unit.fromMetres)
        let scale: Double = {
            if let l, l > 0 { return max(l * 1.3, v * 1.08) }
            let s = DistanceLoad.step(max(v * 1.2, 1))
            return max(1, (v * 1.2 / s).rounded(.up) * s)
        }()
        let x0: CGFloat = 8, x1: CGFloat = 142, y: CGFloat = 62
        func x(_ d: Double) -> CGFloat { x0 + (x1 - x0) * CGFloat(min(max(d / scale, 0), 1)) }
        let step = DistanceLoad.step(scale)
        let beyond = l.map { v > $0 + 0.0001 } ?? false
        let flagColor = flash ? Color.tallyAccent : Color.tallyMuted
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            // Distance marks under the track.
            Path { p in
                var d = 0.0
                while d <= scale + 0.0001 {
                    p.move(to: CGPoint(x: x(d), y: y + 8))
                    p.addLine(to: CGPoint(x: x(d), y: y + 12))
                    d += step
                }
            }
            .stroke(Color.tallyTickMinor, lineWidth: 1.2)
            // Recessed track and today's distance.
            Capsule()
                .fill(LinearGradient(colors: [Dial.wellTop, Dial.wellBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(Color.tallyHairline, lineWidth: 1))
                .frame(width: x1 - x0, height: 7)
                .offset(x: x0, y: y - 3.5)
            Capsule().fill(Color.tallyInk)
                .frame(width: max(7, x(v) - x0), height: 7)
                .offset(x: x0, y: y - 3.5)
            // Last time's flag; its pole cuts through today's fill once that has passed it.
            if let l {
                let fx = x(l)
                if beyond {
                    Rectangle().fill(Dial.wellTop).frame(width: 4.5, height: 7).offset(x: fx - 2.25, y: y - 3.5)
                }
                Rectangle().fill(flagColor).frame(width: 1.5, height: 36).offset(x: fx - 0.75, y: y - 34)
                Path { p in
                    p.move(to: CGPoint(x: fx + 0.75, y: y - 34))
                    p.addLine(to: CGPoint(x: fx + 15, y: y - 29))
                    p.addLine(to: CGPoint(x: fx + 0.75, y: y - 24))
                    p.closeSubpath()
                }
                .fill(flagColor.opacity(flash ? 1 : 0.35))
            }
            // Today's marker: a raised knob at the end of the fill.
            Circle()
                .fill(LinearGradient(colors: [Dial.knobTop, Dial.knobBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Color.tallyTickMinor, lineWidth: 1))
                .overlay(Circle().fill(Color.tallyAccent).frame(width: 5, height: 5).opacity(beyond ? 1 : 0))
                .frame(width: 15, height: 15)
                .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: 3, y: 2)
                .offset(x: x(v) - 7.5, y: y - 7.5)
        }
        .animation(loadSpring, value: metres)
    }
}
