import SwiftUI
import UIKit

// Machined metal: the one material every surface is made of (design canvas "Workout flow", Notes → Material;
// CSS source between metal:begin and metal:end in each phone board). Dark mode is anodised metal, light mode
// brushed aluminium. One recipe, five variants:
//
//   raised   chips, cards, secondary buttons: horizontal brushing, a soft sheen at the top left,
//            a bright top bevel, a darker bottom bevel and three stacked shadows.
//   well     cut into the metal: a hard dark wall top and left, a deeper inner shadow, a bright lip
//            bottom and right, and a darker floor with vertical brushing.
//   pressed  a raised part held down: it sinks 1 pt into a shallow well.
//   knob     the cream selected value: raised recipe with the cream fill.
//   cta      the primary button: cream in dark, dark metal in light; same sheen and bevel.
//
// Base colours keep text contrast at or above the flat Dial Warm surfaces (see `tallyMuted`).
// Views reach this through `.raised(_:)`, `.well(_:)`, `.knob(_:)`, `.metal(_:_:)` and `CTAFill`.

enum MetalSurface {
    case raised, well, pressed, knob, cta
}

// MARK: Press state

private struct MetalPressedKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Set by `PressStyle` and `PrimaryButtonStyle` while the button is held: raised parts draw as `.pressed`,
    /// knobs and CTAs drop their outer shadow.
    var metalPressed: Bool {
        get { self[MetalPressedKey.self] }
        set { self[MetalPressedKey.self] = newValue }
    }
}

extension View {
    /// Any metal surface behind this view, in the given shape.
    func metal<S: InsettableShape>(_ surface: MetalSurface, _ shape: S) -> some View {
        background { MetalView(surface: surface, shape: shape) }
    }
}

// MARK: Recipe

private struct MetalShadow {
    var color: Color
    var radius: CGFloat = 0
    var x: CGFloat = 0
    var y: CGFloat = 0
}

/// A highlight or sheen: an elliptical radial gradient. `center` and `radii` are fractions of the surface size,
/// `stop` is where it fades out (CSS `radial-gradient(rx ry at cx cy, color, transparent stop)`).
private struct MetalSheen {
    var color: Color
    var center: UnitPoint
    var radii: CGSize
    var stop: CGFloat
}

private struct MetalRecipe {
    var top: Color
    var bottom: Color
    var sheen: MetalSheen?
    var brush: Axis? = .horizontal
    var brushOpacity: Double = 0.035
    /// Inner shadows, drawn inside the shape (CSS `inset`).
    var inner: [MetalShadow] = []
    /// 1 px hairline just inside the edge.
    var innerRing: Color?
    /// 1 px hairline just outside the edge.
    var outerRing: Color?
    /// Hard-edged copies of the shape behind it, offset by x/y (CSS spread-less 0-blur outer shadows): lips.
    var lips: [MetalShadow] = []
    /// Up to three soft outer shadows.
    var outer: [MetalShadow] = []
}

private extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(UIColor(hex: hex, alpha: alpha))
    }
    /// Warm shadow colour used in light mode: rgb(60, 40, 20).
    static func warm(_ alpha: Double) -> Color { Color(hex: 0x3C2814, alpha) }
    /// rgb(60, 45, 30)
    static func warmEdge(_ alpha: Double) -> Color { Color(hex: 0x3C2D1E, alpha) }
    /// rgb(120, 100, 70): the cream bevel.
    static func creamEdge(_ alpha: Double) -> Color { Color(hex: 0x786446, alpha) }
    static func lit(_ alpha: Double) -> Color { Color.white.opacity(alpha) }
    static func shade(_ alpha: Double) -> Color { Color.black.opacity(alpha) }
}

private extension MetalRecipe {
    static func make(_ surface: MetalSurface, dark: Bool) -> MetalRecipe {
        switch (surface, dark) {
        case (.raised, true):
            // Canvas top is #302D2A; kept at the Dial Warm #2B2825 so muted text does not lose contrast.
            MetalRecipe(
                top: Color(hex: 0x2B2825), bottom: Color(hex: 0x1B1917),
                sheen: MetalSheen(color: .lit(0.075), center: UnitPoint(x: 0.22, y: -0.08),
                                  radii: CGSize(width: 1.2, height: 0.7), stop: 0.58),
                brushOpacity: 0.035,
                inner: [MetalShadow(color: .lit(0.17), y: 1), MetalShadow(color: .shade(0.65), y: -1)],
                innerRing: .lit(0.035),
                outer: [MetalShadow(color: .shade(0.7), radius: 0.5, y: 1),
                        MetalShadow(color: .shade(0.35), radius: 4, y: 4),
                        MetalShadow(color: .shade(0.38), radius: 14, y: 14)])
        case (.raised, false):
            // Canvas fill is #F7F5F1 → #DEDAD3; lifted slightly so it reads as aluminium without greying text.
            MetalRecipe(
                top: Color(hex: 0xFAF8F5), bottom: Color(hex: 0xE4E0D9),
                sheen: MetalSheen(color: .lit(0.95), center: UnitPoint(x: 0.22, y: -0.08),
                                  radii: CGSize(width: 1.2, height: 0.7), stop: 0.58),
                brushOpacity: 0.03,
                inner: [MetalShadow(color: .lit(1), y: 1), MetalShadow(color: .warmEdge(0.16), y: -1)],
                outerRing: .warmEdge(0.08),
                outer: [MetalShadow(color: .warm(0.18), radius: 0.5, y: 1),
                        MetalShadow(color: .warm(0.09), radius: 4, y: 4),
                        MetalShadow(color: .warm(0.12), radius: 14, y: 14)])
        case (.well, true):
            MetalRecipe(
                top: Color(hex: 0x020202), bottom: Color(hex: 0x0B0A09),
                sheen: MetalSheen(color: .lit(0.035), center: UnitPoint(x: 0.5, y: 1.15),
                                  radii: CGSize(width: 0.9, height: 0.7), stop: 0.7),
                brush: .vertical, brushOpacity: 0.03,
                inner: [MetalShadow(color: .shade(1), x: 2, y: 2),
                        MetalShadow(color: .shade(0.92), radius: 6, y: 7),
                        MetalShadow(color: .shade(0.6), radius: 5, x: 5),
                        MetalShadow(color: .lit(0.07), x: -1, y: -1)],
                lips: [MetalShadow(color: .lit(0.17), x: 1, y: 1), MetalShadow(color: .shade(0.7), x: -1, y: -1)])
        case (.well, false):
            // Canvas floor is #B9B3A9 → #CFCAC1; lifted so muted text inside wells keeps its contrast.
            MetalRecipe(
                top: Color(hex: 0xCCC6BC), bottom: Color(hex: 0xDCD7CE),
                sheen: MetalSheen(color: .lit(0.25), center: UnitPoint(x: 0.5, y: 1.15),
                                  radii: CGSize(width: 0.9, height: 0.7), stop: 0.7),
                brush: .vertical, brushOpacity: 0.04,
                inner: [MetalShadow(color: .warm(0.38), x: 2, y: 2),
                        MetalShadow(color: .warm(0.3), radius: 5, y: 7),
                        MetalShadow(color: .warm(0.16), radius: 4, x: 5),
                        MetalShadow(color: .lit(0.55), x: -1, y: -1)],
                lips: [MetalShadow(color: .lit(1), x: 1, y: 1), MetalShadow(color: .warm(0.2), x: -1, y: -1)])
        case (.pressed, true):
            MetalRecipe(
                top: Color(hex: 0x1A1816), bottom: Color(hex: 0x24211F),
                brushOpacity: 0.02,
                inner: [MetalShadow(color: .shade(0.75), radius: 3, y: 2),
                        MetalShadow(color: .shade(0.8), radius: 0.5, y: 1),
                        MetalShadow(color: .lit(0.06), y: -1)],
                lips: [MetalShadow(color: .lit(0.1), y: 1)])
        case (.pressed, false):
            MetalRecipe(
                top: Color(hex: 0xDAD6CF), bottom: Color(hex: 0xE9E6E0),
                brushOpacity: 0.03,
                inner: [MetalShadow(color: .warm(0.28), radius: 2.5, y: 2),
                        MetalShadow(color: .warm(0.2), radius: 0.5, y: 1)],
                lips: [MetalShadow(color: .lit(1), y: 1)])
        case (.knob, true):
            // Cream: canvas #FFFCF5 → #DCD2C3, kept at #FFFCF6 → #DED6CA for the dark text on it.
            MetalRecipe(
                top: Color(hex: 0xFFFCF6), bottom: Color(hex: 0xDED6CA),
                sheen: MetalSheen(color: .lit(0.9), center: UnitPoint(x: 0.3, y: 0),
                                  radii: CGSize(width: 1.4, height: 0.9), stop: 0.55),
                brushOpacity: 0.035,
                inner: [MetalShadow(color: .lit(1), y: 1), MetalShadow(color: .creamEdge(0.28), y: -2)],
                outer: [MetalShadow(color: .shade(0.6), radius: 0.5, y: 1),
                        MetalShadow(color: .shade(0.5), radius: 2, y: 2),
                        MetalShadow(color: .shade(0.4), radius: 9, y: 8)])
        case (.knob, false):
            MetalRecipe(
                top: Color(hex: 0xFFFFFF), bottom: Color(hex: 0xF3F2EE),
                sheen: MetalSheen(color: .lit(1), center: UnitPoint(x: 0.3, y: 0),
                                  radii: CGSize(width: 1.4, height: 0.9), stop: 0.6),
                brushOpacity: 0.03,
                inner: [MetalShadow(color: .lit(1), y: 1), MetalShadow(color: .warmEdge(0.16), y: -1)],
                outerRing: .warmEdge(0.08),
                outer: [MetalShadow(color: .warm(0.2), radius: 0.5, y: 1),
                        MetalShadow(color: .warm(0.14), radius: 2, y: 2),
                        MetalShadow(color: .warm(0.14), radius: 9, y: 8)])
        case (.cta, true):
            // Cream CTA: canvas #FFFDF8 → #DFD5C6, kept at #E4DCCF at the bottom for the label.
            MetalRecipe(
                top: Color(hex: 0xFFFDF8), bottom: Color(hex: 0xE4DCCF),
                sheen: MetalSheen(color: .lit(0.95), center: UnitPoint(x: 0.25, y: -0.1),
                                  radii: CGSize(width: 1.2, height: 1.2), stop: 0.5),
                brushOpacity: 0.04,
                inner: [MetalShadow(color: .lit(1), y: 1), MetalShadow(color: .creamEdge(0.28), y: -2)],
                outer: [MetalShadow(color: .shade(0.65), radius: 0.5, y: 1),
                        MetalShadow(color: .shade(0.4), radius: 4, y: 4),
                        MetalShadow(color: .shade(0.45), radius: 13, y: 12)])
        case (.cta, false):
            // Dark metal CTA: canvas top #45403B, kept at #3A3531 for the light label.
            MetalRecipe(
                top: Color(hex: 0x3A3531), bottom: Color(hex: 0x151210),
                sheen: MetalSheen(color: .lit(0.22), center: UnitPoint(x: 0.25, y: -0.1),
                                  radii: CGSize(width: 1.2, height: 1.2), stop: 0.5),
                brushOpacity: 0.05,
                inner: [MetalShadow(color: .lit(0.28), y: 1), MetalShadow(color: .shade(0.55), y: -1)],
                outer: [MetalShadow(color: .shade(0.35), radius: 0.5, y: 1),
                        MetalShadow(color: .shade(0.18), radius: 4, y: 4),
                        MetalShadow(color: .shade(0.22), radius: 13, y: 12)])
        }
    }
}

// MARK: Drawing

struct MetalView<S: InsettableShape>: View {
    let surface: MetalSurface
    let shape: S
    @Environment(\.colorScheme) private var scheme
    @Environment(\.metalPressed) private var held

    var body: some View {
        // A held raised part becomes a pressed one; held knobs and CTAs only lose their lift.
        let kind: MetalSurface = held && surface == .raised ? .pressed : surface
        let r = MetalRecipe.make(kind, dark: scheme == .dark)
        let outer = held && (surface == .knob || surface == .cta) ? Array(r.outer.prefix(2)) : r.outer
        ZStack {
            ForEach(r.lips.indices, id: \.self) { i in
                shape.fill(r.lips[i].color).offset(x: r.lips[i].x, y: r.lips[i].y)
            }
            if let ring = r.outerRing {
                shape.inset(by: -1).fill(ring)
            }
            shape
                .fill(LinearGradient(colors: [r.top, r.bottom], startPoint: .top, endPoint: .bottom))
                .modifier(OuterShadows(shadows: outer))
            ZStack {
                if let axis = r.brush {
                    Image(uiImage: axis == .horizontal ? MetalTexture.horizontal : MetalTexture.vertical)
                        .resizable(resizingMode: .tile)
                        .opacity(r.brushOpacity / MetalTexture.peak)
                }
                if let sheen = r.sheen { SheenView(sheen: sheen) }
                ForEach(r.inner.indices, id: \.self) { i in
                    InnerShadow(shape: shape, shadow: r.inner[i])
                }
                if let ring = r.innerRing { shape.strokeBorder(ring, lineWidth: 1) }
            }
            .clipShape(shape)
        }
        // An explicit .pressed surface sinks itself; a held button is sunk by its ButtonStyle.
        .offset(y: surface == .pressed ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct OuterShadows: ViewModifier {
    let shadows: [MetalShadow]
    func body(content: Content) -> some View {
        let s = shadows + Array(repeating: MetalShadow(color: .clear), count: max(0, 3 - shadows.count))
        content
            .shadow(color: s[0].color, radius: s[0].radius, x: s[0].x, y: s[0].y)
            .shadow(color: s[1].color, radius: s[1].radius, x: s[1].x, y: s[1].y)
            .shadow(color: s[2].color, radius: s[2].radius, x: s[2].x, y: s[2].y)
    }
}

/// Everything outside a shape, for inner shadows.
private struct Outside<S: Shape>: Shape {
    let shape: S
    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -40, dy: -40))
        p.addPath(shape.path(in: rect))
        return p
    }
}

private struct InnerShadow<S: InsettableShape>: View {
    let shape: S
    let shadow: MetalShadow
    var body: some View {
        Outside(shape: shape)
            .fill(shadow.color, style: FillStyle(eoFill: true))
            .offset(x: shadow.x, y: shadow.y)
            .blur(radius: shadow.radius)
    }
}

private struct SheenView: View {
    let sheen: MetalSheen
    var body: some View {
        Canvas { ctx, size in
            let rx = max(size.width * sheen.radii.width, 1)
            let ry = max(size.height * sheen.radii.height, 1)
            ctx.translateBy(x: size.width * sheen.center.x, y: size.height * sheen.center.y)
            ctx.scaleBy(x: rx, y: ry)
            let g = Gradient(stops: [.init(color: sheen.color, location: 0),
                                     .init(color: sheen.color.opacity(0), location: sheen.stop)])
            ctx.fill(Path(CGRect(x: -1, y: -1, width: 2, height: 2)),
                     with: .radialGradient(g, center: .zero, startRadius: 0, endRadius: 1))
        }
    }
}

// MARK: Brushing

/// Tiled brushing: fine streaks of light and dark at full strength, drawn at a few percent opacity.
/// Generated once with a fixed seed so screenshots are stable. Tiles seamlessly in both directions.
enum MetalTexture {
    /// Highest alpha in the texture; surfaces divide their opacity by this.
    static let peak: Double = 1
    static let horizontal = make(vertical: false)
    static let vertical = make(vertical: true)

    private static func make(vertical: Bool) -> UIImage {
        let along = 256, across = 96  // pixels along and across the grain
        let w = vertical ? across : along, h = vertical ? along : across
        var rng = SplitMix(seed: vertical ? 7 : 3)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for line in 0..<across {
            // Each streak has its own brightness and a slow wobble along its length (whole periods, so it tiles).
            let base = rng.unit() * 2 - 1
            let amp = rng.unit() * 0.5
            let freq = Double(1 + Int(rng.unit() * 3))
            let phase = rng.unit() * 2 * .pi
            for t in 0..<along {
                let wobble = sin(Double(t) / Double(along) * 2 * .pi * freq + phase) * amp
                let grain = (rng.unit() * 2 - 1) * 0.15
                let v = max(-1, min(1, base * 0.8 + wobble * 0.5 + grain))
                let x = vertical ? line : t, y = vertical ? t : line
                let i = (y * w + x) * 4
                let a = UInt8(abs(v) * 255)
                let c: UInt8 = v > 0 ? a : 0  // premultiplied white or black
                bytes[i] = c; bytes[i + 1] = c; bytes[i + 2] = c; bytes[i + 3] = a
            }
        }
        let data = Data(bytes) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return UIImage() }
        // Two pixels per point: streaks finer than a point, like the 1 px CSS stripes.
        return UIImage(cgImage: cg, scale: 2, orientation: .up)
    }

    private struct SplitMix {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    }
}
