import SwiftUI
import UIKit
import CoreMotion

// Prototype of the "metal card + glass controls" look (design/language/gen/e-metal-card-glass-controls.jpg).
//
//   heroPlate   the one metal card per screen (the current set): a satin plate with a thin bevelled edge.
//               A gradient fill, one gradient hairline and one soft shadow; it never repeats in a list.
//   bezel       a recessed window with a thin polished ring around it (the weight ruler).
//   glass       Liquid Glass on iOS 26, a thin material before that. Floating controls only.
//   SetDisc     the set marker: hollow planned, ink done, accent ring current, amber peak for a record.
//
// List rows use none of these surfaces: they are text and one disc on the bare background.

/// Lettering that burns like embers: a dusty vermilion line, soft orange at its end, with warm patches
/// that appear, wander and die irregularly, a fast small flicker on top, and now and then a short flare.
/// Driven by smooth noise, so it never repeats and never pulses as a whole. Still under Reduce Motion.
enum Ember {
    private static let cool = SIMD3<Double>(0.860, 0.270, 0.165)   // DB452A
    private static let warm = SIMD3<Double>(0.955, 0.610, 0.320)   // F49C52

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func hash(_ i: Int, _ j: Int) -> Double {
        var h = UInt64(bitPattern: Int64(i &* 374761393 &+ j &* 668265263))
        h = (h ^ (h >> 13)) &* 1274126177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65535
    }

    /// Smooth value noise, 0 … 1.
    static func noise(_ x: Double, _ y: Double) -> Double {
        let xi = Int(floor(x)), yi = Int(floor(y))
        let fx = x - floor(x), fy = y - floor(y)
        let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
        let a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1)
        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
    }

    /// How hot the letters are at `x` (0 leading … 1 trailing) at time `t` seconds.
    private static func heat(_ x: Double, _ t: Double) -> Double {
        let end = smooth(0.80, 1.0, x) * 0.5
        // Patches: slow shapes that wander right; squared so most of the line stays cool.
        let patch = pow(noise(x * 3.4 - t * 0.45, t * 0.55), 3.0) * 1.25
        // Flicker: finer and much faster, scales the patches rather than the whole line.
        let flicker = 0.45 + 1.0 * noise(x * 9 + 17, t * 3.4)
        // Flares: rare, short, somewhere along the line.
        let when = pow(noise(t * 1.7, 91), 7) * 6
        let where_ = noise(t * 0.23, 33)
        let flare = when * exp(-pow((x - where_) / 0.12, 2))
        return min(1, max(0, end + patch * flicker + flare - 0.06))
    }

    static func text(at t: Double) -> LinearGradient {
        let stops = (0...24).map { i -> Gradient.Stop in
            let x = Double(i) / 24
            let c = cool + (warm - cool) * heat(x, t)
            return .init(color: Color(red: c.x, green: c.y, blue: c.z), location: x)
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }

    /// The lamp under the glass: a small irregular flutter, about ±4 %.
    static func lamp(_ t: Double) -> Double {
        (noise(t * 2.6, 7) - 0.5) * 0.06 + (noise(t * 7.5, 19) - 0.5) * 0.03
    }
}

/// The primary button's label: ember lettering with one small glow, redrawn about 20 times a second.
struct EmberText: View {
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { ctx in
            let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Text(title)
                .foregroundStyle(Ember.text(at: t))
                .shadow(color: Color(UIColor(hex: 0xE8502E, alpha: 0.42)), radius: 5)
        }
    }
}

extension Color {
    /// Records only: the amber peak.
    static let tallyRecord = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(hex: 0xF2B441) : UIColor(hex: 0xC98A14) })
}

private func dyn(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: da) : UIColor(hex: light, alpha: la) })
}

extension View {
    /// The current-set card: a photographed plate of dark anodised metal with a machined edge, sliced
    /// into nine so it stretches. One image and one shadow. Always dark, like an instrument face.
    func heroPlate() -> some View {
        background {
            Image("MetalCard")
                .resizable(capInsets: EdgeInsets(top: 28, leading: 28, bottom: 28, trailing: 28), resizingMode: .stretch)
                .shadow(color: .black.opacity(0.5), radius: 16, y: 10)
                .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
    }

    /// The ruler window: a polished round wire around a sunken floor, computed per pixel in
    /// Bezel.metal. The reflection follows the phone's tilt.
    func bezel() -> some View {
        background { WireBezel().allowsHitTesting(false) }
    }

    /// A floating glass control: Liquid Glass on iOS 26 (a thin material before), with a specular rim so
    /// it reads as glass on the dark background too. `tint` makes the glossy primary: a lit top half,
    /// a bright rim and a soft glow of its own colour.
    @ViewBuilder
    func glass<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View {
        let rim = shape.strokeBorder(
            LinearGradient(stops: [.init(color: .white.opacity(tint == nil ? 0.55 : 0.75), location: 0),
                                   .init(color: .white.opacity(0.08), location: 0.45),
                                   .init(color: .white.opacity(0.04), location: 0.7),
                                   .init(color: .white.opacity(tint == nil ? 0.28 : 0.4), location: 1)],
                           startPoint: .top, endPoint: .bottom),
            lineWidth: 1.2)
        let sheen = shape.inset(by: 3)
            .fill(LinearGradient(stops: [.init(color: .white.opacity(tint == nil ? 0.10 : 0.34), location: 0),
                                         .init(color: .white.opacity(0), location: 0.5)],
                                 startPoint: .top, endPoint: .bottom))
        if let tint {
            // The primary: real Liquid Glass carrying the accent, nothing drawn on top of it.
            if #available(iOS 26.0, *) {
                self.glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                self.background { shape.fill(tint) }
            }
        } else if #available(iOS 26.0, *) {
            self
                .glassEffect(.regular.interactive(), in: shape)
                .overlay { sheen.allowsHitTesting(false) }
                .overlay { rim.allowsHitTesting(false) }
        } else {
            self
                .background { shape.fill(.ultraThinMaterial) }
                .overlay { sheen.allowsHitTesting(false) }
                .overlay { rim.allowsHitTesting(false) }
        }
    }
}

/// The set marker. The number sits in the disc; a record shows the peak instead.
struct SetDisc: View {
    enum State { case planned, done, current, record }
    let number: Int
    let state: State
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            switch state {
            case .planned:
                Circle().strokeBorder(Color.tallyTickMinor, lineWidth: 1.5)
            case .current:
                Circle().strokeBorder(Color.tallyAccent, lineWidth: 2)
            case .done:
                Circle().fill(Color.tallyInk)
            case .record:
                Circle().fill(Color.tallyRecord)
            }
            if state == .record {
                Peak().fill(Color(UIColor(hex: 0x21170A))).frame(width: size * 0.42, height: size * 0.36)
                    .offset(y: -0.5)
            } else {
                Text("\(number)")
                    .font(.text(size * 0.46, .bold).monospacedDigit())
                    .foregroundStyle(state == .done ? Color.tallyOnInk
                                     : state == .current ? Color.tallyAccent : Color.tallyMuted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The record glyph: a peak (a triangle with a softened top).
struct Peak: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX - r.width * 0.08, y: r.minY + r.height * 0.1))
            p.addQuadCurve(to: CGPoint(x: r.midX + r.width * 0.08, y: r.minY + r.height * 0.1),
                           control: CGPoint(x: r.midX, y: r.minY - r.height * 0.06))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// The round equipment icon before an exercise name.
struct EquipmentTile: View {
    let symbol: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(Color.tallyInk)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.tallyInk.opacity(0.09)))
            .accessibilityHidden(true)
    }

    static func symbol(_ e: Equipment?) -> String {
        switch e {
        case .machine, .smithMachine: "square.stack.3d.up.fill"
        case .cable, .band: "cable.connector"
        case .bodyweight: "figure.strengthtraining.functional"
        default: "dumbbell.fill"
        }
    }
}


/// The loaded end of the bar, from photographs: one side's plates on the sleeve, heaviest at the back,
/// the front plate at a fixed spot so the rest run off the card's edge. Decoration: the numeral says it.
struct PhotoBarbell: View {
    let plates: [PlateSpec]
    /// Height of a full-size (25 kg) plate.
    var size: CGFloat = 176

    private static func asset(_ f: PlateFinish) -> (name: String, w: CGFloat, h: CGFloat) {
        switch f {
        case .red: ("Plate25", 270, 444)
        case .blue: ("Plate20", 270, 444)
        case .yellow: ("Plate15", 264, 444)
        case .green: ("Plate10", 211, 344)
        case .white: ("Plate5", 199, 295)
        default: ("Plate2_5", 123, 217)
        }
    }

    var body: some View {
        let k = size / 444
        // Front (lightest) plate first; each one behind sits further right along the sleeve.
        let front = Array(plates.reversed().prefix(7))
        var x: CGFloat = 0
        let placed: [(name: String, w: CGFloat, h: CGFloat, x: CGFloat)] = front.map { p in
            let a = Self.asset(p.finish)
            let item = (a.name, a.w * k, a.h * k, x)
            x += a.w * k * 0.2
            return item
        }
        return ZStack {
            ForEach(Array(placed.enumerated().reversed()), id: \.offset) { _, p in
                Image(p.name).resizable().frame(width: p.w, height: p.h)
                    .saturation(0.82).brightness(-0.1)
                    .offset(x: p.x + p.w * 0.12)
            }
            Image("Sleeve").resizable().frame(width: 322 * k * 0.62, height: 172 * k * 0.62)
                .offset(x: -322 * k * 0.62 * 0.36)
        }
        .frame(width: 1, height: 1)
        .accessibilityHidden(true)
    }
}


/// The phone's tilt (gravity x, y), smoothed, for the bezel's reflection. Runs only while a bezel is on
/// screen; stays at zero where there is no motion sensor (the simulator).
@MainActor @Observable
final class Tilt {
    static let shared = Tilt()
    private(set) var x: Double = 0
    private(set) var y: Double = 0
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var users = 0

    func start() {
        users += 1
        guard users == 1, motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                // Resting pose is about 35 degrees back from upright; steer around that.
                let tx = g.x, ty = g.y + 0.8
                let nx = self.x + (tx - self.x) * 0.25, ny = self.y + (ty - self.y) * 0.25
                if abs(nx - self.x) > 0.002 || abs(ny - self.y) > 0.002 { self.x = nx; self.y = ny }
            }
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { motion.stopDeviceMotionUpdates() }
    }
}

struct WireBezel: View {
    /// With a floor it is a sunken window (the ruler, a well); without, only the wire (a ring round a key).
    var floor = true
    var wire: CGFloat = 2.6
    /// Corner radius; nil is a capsule or circle (half the height).
    var radius: CGFloat?
    private var tilt = Tilt.shared
    @Environment(\.displayScale) private var scale
    #if DEBUG
    /// `-bezelTilt x,y` fixes the tilt for screenshots.
    private static let fixed: CGPoint? = {
        guard let v = UserDefaults.standard.string(forKey: "bezelTilt")?.split(separator: ",").compactMap({ Double($0) }),
              v.count == 2 else { return nil }
        return CGPoint(x: v[0], y: v[1])
    }()
    #endif

    init(floor: Bool = true, wire: CGFloat = 2.6, radius: CGFloat? = nil) {
        self.floor = floor; self.wire = wire; self.radius = radius
    }

    var body: some View {
        var t = CGPoint(x: tilt.x, y: tilt.y)
        #if DEBUG
        if let f = Self.fixed { t = f }
        #endif
        return GeometryReader { g in
            let r = min(radius ?? .infinity, min(g.size.width, g.size.height) / 2)
            if r > 2, let img = WireBezelImage.cached(radius: r, wire: wire, floor: floor, tilt: t, scale: scale) {
                Image(decorative: img, scale: scale)
                    .resizable(capInsets: EdgeInsets(top: r, leading: r, bottom: r, trailing: r), resizingMode: .stretch)
            }
        }
        .onAppear { tilt.start() }
        .onDisappear { tilt.stop() }
    }
}

/// The bezel, computed per pixel: a polished round wire bent round a sunken floor.
/// The distance to the outline gives the position across the wire, which gives the normal of a round
/// tube; the tube reflects a small studio (a softbox overhead, a dark horizon, a grey floor) plus one
/// point light, both moved by the tilt. Only the corners are drawn (a tile two radii wide); the straight
/// runs are its middle row and column stretched. Tiles are shared between every surface of one radius.
/// The same maths as a fragment shader is in design/language/proto/Bezel.metal.
enum WireBezelImage {
    @MainActor private static var cache: [String: CGImage] = [:]

    @MainActor static func cached(radius: CGFloat, wire: CGFloat, floor: Bool, tilt: CGPoint, scale: CGFloat) -> CGImage? {
        let qx = (tilt.x * 50).rounded() / 50, qy = (tilt.y * 50).rounded() / 50
        let key = "\(Int(radius * scale))-\(wire)-\(floor)-\(qx)-\(qy)"
        if let hit = cache[key] { return hit }
        if cache.count > 48 { cache.removeAll(keepingCapacity: true) }
        let img = render(height: radius * 2, wire: wire, floor: floor, tilt: CGPoint(x: qx, y: qy), scale: scale)
        cache[key] = img
        return img
    }

    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func render(height: CGFloat, wire: CGFloat, floor: Bool, tilt: CGPoint, scale: CGFloat) -> CGImage? {
        let h = Int((height * scale).rounded()) + 2, w = h
        guard h > 4 else { return nil }
        let r = Float(h) / 2 - 1, a = Float(wire * scale) / 2, wireW = a * 2
        let tx = Float(tilt.x), ty = Float(tilt.y)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        // Light, normalised once.
        var l = SIMD3<Float>(-0.35 + tx * 1.2, -0.75 + ty * 1.2, 0.65)
        l /= (l * l).sum().squareRoot()
        var hv = l + SIMD3<Float>(0, 0, 1)
        hv /= (hv * hv).sum().squareRoot()
        for y in 0..<h {
            for x in 0..<w {
                let pxx = Float(x) + 0.5 - Float(w) / 2, pyy = Float(y) + 0.5 - Float(h) / 2
                let qx = max(abs(pxx) - 1, 0), qy = max(abs(pyy) - 1, 0) * (pyy < 0 ? -1 : 1)
                let len = max((qx * qx + qy * qy).squareRoot(), 0.0001)
                let d = len - r
                let outer = 1 - smooth(-1.2, 0.2, d)
                if outer <= 0 { continue }
                let gx = (pxx < 0 ? -qx : qx) / len, gy = qy / len
                let onWire = smooth(-wireW - 0.8, -wireW + 0.8, d)
                // Floor.
                let depth = -d - wireW
                let shade = smooth(0, r * 0.75, depth)
                let topness = min(1, max(0, 0.5 - pyy / Float(h)))
                let fl = 0.012 + (0.085 - 0.012) * shade * (1 - 0.75 * topness)
                // Wire.
                let tt = min(1, max(-1, (d + a) / a))
                let nz = max(1 - tt * tt, 0).squareRoot()
                let n = SIMD3<Float>(gx * tt, gy * tt, nz)
                let refl = SIMD3<Float>(2 * nz * n.x, 2 * nz * n.y, 2 * nz * nz - 1)
                let up = -refl.y + ty * 0.9, side = refl.x - tx * 0.9
                var box = smooth(0.25, 0.55, up) * (1 - smooth(0.80, 0.98, up))
                box *= 1 - 0.35 * smooth(0.2, 0.9, abs(side))
                let horizon = 1 - smooth(0, 0.22, abs(up + 0.02))
                let ground = smooth(0.1, 0.8, -up) * 0.30
                let env = 0.16 + box * 0.95 + ground - horizon * 0.12
                let spec = powf(max((n * hv).sum(), 0), 90) * 1.3
                var lum = env * (0.55 + 0.45 * nz) + spec
                lum *= smooth(1.0, 0.72, abs(tt)) * 0.9 + 0.1
                let steel = powf(min(1, max(0, lum * 0.94)), 1 / 1.6)
                let alpha = floor ? outer : outer * onWire
                let c = floor ? fl + (steel - fl) * onWire : steel
                let v = UInt8(min(255, max(0, c * alpha * 255)))
                let i = (y * w + x) * 4
                px[i] = v; px[i + 1] = v; px[i + 2] = v; px[i + 3] = UInt8(alpha * 255)
            }
        }
        return px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }
}


/// The primary button: smoked glass lit from inside. Real Liquid Glass underneath; over it one
/// computed layer (a dark tint, a vermilion light pooled along the lower edge as if a lamp sat under
/// the glass, a faint softbox on the upper shoulder) and the same polished wire as the bezel.
/// The red is light, not paint: the label carries the accent, the button stays dark.
extension View {
    @ViewBuilder
    func primaryGlass() -> some View {
        let lit = self
            .background { GlassPill().allowsHitTesting(false) }
            .overlay { WireBezel(floor: false, wire: 2).allowsHitTesting(false) }
        if #available(iOS 26.0, *) {
            lit.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            lit.background { Capsule().fill(.ultraThinMaterial) }
        }
    }
}

struct GlassPill: View {
    private var tilt = Tilt.shared
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The lamp under the glass flutters a little, irregularly.
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { ctx in
            pill.brightness(reduceMotion ? 0 : Ember.lamp(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)))
        }
    }

    private var pill: some View {
        var t = CGPoint(x: tilt.x, y: tilt.y)
        #if DEBUG
        if let v = UserDefaults.standard.string(forKey: "bezelTilt")?.split(separator: ",").compactMap({ Double($0) }), v.count == 2 {
            t = CGPoint(x: v[0], y: v[1])
        }
        #endif
        return GeometryReader { g in
            let r = min(g.size.width, g.size.height) / 2
            if r > 2, let img = GlassPillImage.cached(radius: r, tilt: t, scale: scale) {
                Image(decorative: img, scale: scale)
                    .resizable(capInsets: EdgeInsets(top: r, leading: r, bottom: r, trailing: r), resizingMode: .stretch)
            }
        }
        .shadow(color: Color(UIColor(hex: 0xE0492C, alpha: 0.18)), radius: 9, y: 5)
        .onAppear { tilt.start() }
        .onDisappear { tilt.stop() }
    }
}

enum GlassPillImage {
    @MainActor private static var cache: [String: CGImage] = [:]

    @MainActor static func cached(radius: CGFloat, tilt: CGPoint, scale: CGFloat) -> CGImage? {
        let qx = (tilt.x * 50).rounded() / 50, qy = (tilt.y * 50).rounded() / 50
        let key = "\(Int(radius * scale))-\(qx)-\(qy)"
        if let hit = cache[key] { return hit }
        if cache.count > 24 { cache.removeAll(keepingCapacity: true) }
        let img = render(radius: radius, tilt: CGPoint(x: qx, y: qy), scale: scale)
        cache[key] = img
        return img
    }

    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func render(radius: CGFloat, tilt: CGPoint, scale: CGFloat) -> CGImage? {
        let h = Int((radius * 2 * scale).rounded()) + 2, w = h
        guard h > 6 else { return nil }
        let r = Float(h) / 2 - 1
        let tx = Float(tilt.x), ty = Float(tilt.y)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let pxx = Float(x) + 0.5 - Float(w) / 2, pyy = Float(y) + 0.5 - Float(h) / 2
                let qx = max(abs(pxx) - 1, 0), qy = max(abs(pyy) - 1, 0) * (pyy < 0 ? -1 : 1)
                let len = max((qx * qx + qy * qy).squareRoot(), 0.0001)
                let d = len - r
                let alpha = 1 - smooth(-1.0, 0.3, d)
                if alpha <= 0 { continue }
                let gx = (pxx < 0 ? -qx : qx) / len, gy = qy / len
                let u = min(1, max(0, -d / r))                       // 0 at the rim, 1 on the centre line
                let m = powf(1 - u, 2.4) * 0.96
                let nz = (1 - m * m).squareRoot()
                let n = SIMD3<Float>(gx * m, gy * m, nz)
                let refl = SIMD3<Float>(2 * nz * n.x, 2 * nz * n.y, 2 * nz * nz - 1)
                let up = -refl.y + ty * 0.9, side = refl.x - tx * 0.9
                // Smoke: darker toward the rim.
                let smoke = 0.34 + 0.30 * (1 - smooth(0.0, 0.6, u))
                // The lamp under the glass: a hot line hugging the lower rim, a wide soft pool above it.
                let below = smooth(-0.15, 0.85, gy)
                let line = smooth(0.24, 0.03, u) * below
                let pool = smooth(1.0, 0.10, u) * below * 0.42
                let lamp = min(1, line + pool) * (1 - 0.35 * smooth(0.5, 1.0, abs(gx)))
                // Softbox on the upper shoulder, faint.
                var box = smooth(0.18, 0.50, up) * (1 - smooth(0.70, 0.99, up))
                box *= 1 - 0.3 * smooth(0.3, 1.0, abs(side))
                let hot = smooth(0.55, 1.0, lamp)
                // The filament itself: a thin yellow-white core just inside the lower rim.
                let core = smooth(0.02, 0.07, u) * smooth(0.16, 0.08, u) * smooth(0.35, 0.95, gy)
                var c = SIMD3<Float>(0.86, 0.24, 0.10) * (lamp * 0.64) + SIMD3<Float>(1.0, 0.55, 0.28) * (0.14 * hot)
                c += SIMD3<Float>(1.0, 0.62, 0.36) * (0.16 * core)
                // Glass detail: the softbox on the upper shoulder, and a second, thinner inner reflection
                // below it, as thick glass shows.
                c += SIMD3<Float>(1, 1, 1) * (0.16 * box)
                let inner = smooth(0.30, 0.36, u) * smooth(0.46, 0.38, u) * smooth(0.2, 0.95, -gy)
                c += SIMD3<Float>(1.0, 0.86, 0.80) * (0.10 * inner)
                let a = min(1, smoke + lamp * 0.5 + 0.16 * core + 0.16 * box + 0.1 * inner) * alpha
                c = c * alpha + SIMD3<Float>(0.02, 0.018, 0.016) * (smoke * alpha)
                let i = (y * w + x) * 4
                px[i] = UInt8(min(255, max(0, min(c.x, a) * 255)))
                px[i + 1] = UInt8(min(255, max(0, min(c.y, a) * 255)))
                px[i + 2] = UInt8(min(255, max(0, min(c.z, a) * 255)))
                px[i + 3] = UInt8(a * 255)
            }
        }
        return px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }
}
