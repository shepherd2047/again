import SwiftUI
import UIKit

// The load drawing beside the weight in the live hero row: barbell sleeve, dumbbell or a
// machine / cable weight stack. All are drawn in a 150 × 100 design box with steel gradients,
// a soft shadow and a sub 12 caption, and recompute as the weight changes. Last time's load is a
// faint outline (or pin marker) behind; going above it plays one light haptic and briefly
// lights the ghost in the accent. See design/dial-style.md (W3) for the barbell values.

struct LoadGraphic: View {
    enum Kind { case barbell, dumbbell, machine, cable }

    let kind: Kind
    let totalKg: Double
    /// Last time's weight for this set, if any.
    let lastKg: Double?
    let unit: WeightUnit
    @State private var flash = false

    /// Which drawing an exercise gets; nil hides it (bodyweight, kettlebell, timed work and so on).
    static func kind(equipment: Equipment?, type: LogType) -> Kind? {
        guard type == .weightReps else { return nil }
        switch equipment {
        case .barbell?: return .barbell
        case .dumbbell?: return .dumbbell
        case .machine?: return .machine
        case .cable?: return .cable
        default: return nil
        }
    }

    private var caption: String? {
        switch kind {
        case .barbell: return BarbellLoad.perSide(totalKg, unit).map(BarbellLoad.caption)
        case .dumbbell: return "\(Fmt.number(unit.fromKg(totalKg))) \(unit.rawValue) each"
        case .machine, .cable: return StackLoad.caption(totalKg, unit)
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
            .onChange(of: totalKg) { old, new in
                guard let last = lastKg, old <= last + 0.001, new > last + 0.001 else { return }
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
        case .barbell: BarbellDrawing(totalKg: totalKg, lastKg: lastKg, unit: unit, flash: flash)
        case .dumbbell: DumbbellDrawing(totalKg: totalKg, lastKg: lastKg, unit: unit, flash: flash)
        case .machine: StackDrawing(totalKg: totalKg, lastKg: lastKg, unit: unit, flash: flash, cable: false)
        case .cable: StackDrawing(totalKg: totalKg, lastKg: lastKg, unit: unit, flash: flash, cable: true)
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
        let gap: CGFloat = 3
        let need = plates.reduce(CGFloat(0)) { $0 + $1.width + gap } + 12
        let squeeze = min(1, 91 / max(need, 1))
        var x: CGFloat = 56
        var out: [PlacedPlate] = []
        for (i, p) in plates.enumerated() {
            let w = p.width * squeeze
            out.append(PlacedPlate(id: "\(i)-\(p.weight)", x: x, y: 50 - p.height / 2, w: w, h: p.height, finish: p.finish))
            x += w + gap * squeeze
        }
        return (out, x, 12 * max(squeeze, 0.6))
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
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            GhostPlates(plates: ghost, color: Color.tallyMuted.opacity(0.55))
            ZStack(alignment: .topLeading) {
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
            .compositingGroup()
            .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: scheme == .dark ? 7 : 6, y: 8)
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
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 150, height: 100)
            GhostPlates(plates: ghost, color: Color.tallyMuted.opacity(0.55))
            ZStack(alignment: .topLeading) {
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
            .compositingGroup()
            .shadow(color: LoadPalette.shadow(dark: scheme == .dark), radius: scheme == .dark ? 7 : 6, y: 8)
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

    /// First plate number shown, so the pin stays in view with a few plates under it.
    static func windowStart(pin: Int, visible: Int) -> Int {
        pin <= visible - 3 ? 1 : pin - (visible - 4)
    }
}

/// A selectorized weight stack in its frame. Plates down to the pin are lifted and lit,
/// the rest sit dim. The cable variant adds a pulley and cable on top.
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
        let start = StackLoad.windowStart(pin: pin, visible: visible)
        let range = start..<(start + visible)
        let lastPin = lastKg.map { StackLoad.pin($0, unit) }
        let dark = scheme == .dark
        let lit = LinearGradient(colors: dark ? [LoadPalette.c(0xF4F2EF), LoadPalette.c(0xBDB8B1)]
                                              : [LoadPalette.c(0x5A544F), LoadPalette.c(0x2A2623)],
                                 startPoint: .top, endPoint: .bottom)
        let dim = LinearGradient(colors: dark ? [LoadPalette.c(0x3A3633), LoadPalette.c(0x262321)]
                                              : [LoadPalette.c(0xD3CCC1), LoadPalette.c(0xBFB7AB)],
                                 startPoint: .top, endPoint: .bottom)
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
            // Last time's pin: a short mark left of the stack.
            if let lastPin, lastPin > 0, range.contains(lastPin) {
                let y = headTop + 9 + CGFloat(lastPin - start) * pitch + plateHeight / 2
                Capsule()
                    .fill(flash ? Color.tallyAccent : Color.tallyMuted.opacity(0.7))
                    .frame(width: 10, height: 2)
                    .offset(x: 20, y: y - 1)
            }
        }
        .animation(loadSpring, value: totalKg)
    }
}
