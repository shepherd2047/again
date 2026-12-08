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

    /// A photographed pill button (glossy red primary, smoked dark secondary), stretched in the middle.
    func pill(red: Bool) -> some View {
        background {
            Image(red ? "PillRed" : "PillDark")
                .resizable(capInsets: EdgeInsets(top: 0, leading: 34, bottom: 0, trailing: 34), resizingMode: .stretch)
                .allowsHitTesting(false)
        }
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
            self
                .background {
                    shape.fill(LinearGradient(colors: [tint, tint.mix(with: .black, by: 0.22)],
                                              startPoint: .top, endPoint: .bottom))
                        .shadow(color: tint.opacity(0.45), radius: 14, y: 6)
                }
                .overlay { sheen.allowsHitTesting(false) }
                .overlay { rim.allowsHitTesting(false) }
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
    /// With a floor it is a sunken window (the ruler); without, only the wire (the ring round a key).
    var floor = true
    var wire: CGFloat = 2.6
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

    var body: some View {
        var t = CGPoint(x: tilt.x, y: tilt.y)
        #if DEBUG
        if let f = Self.fixed { t = f }
        #endif
        return GeometryReader { g in
            let r = g.size.height / 2
            if let img = WireBezelImage.render(height: g.size.height, wire: wire, floor: floor, tilt: t, scale: scale) {
                Image(decorative: img, scale: scale)
                    .resizable(capInsets: EdgeInsets(top: 0, leading: r, bottom: 0, trailing: r), resizingMode: .stretch)
            }
        }
        .onAppear { tilt.start() }
        .onDisappear { tilt.stop() }
    }
}

/// The bezel, computed per pixel: a polished round wire bent into a capsule around a sunken floor.
/// The distance to the capsule gives the position across the wire, which gives the normal of a round
/// tube; the tube reflects a small studio (a softbox overhead, a dark horizon, a grey floor) plus one
/// point light, both moved by the tilt. Only the two round ends and one column between them are drawn
/// (about 25 000 pixels); the straight run is that column stretched. The same maths as a fragment
/// shader is in design/language/proto/Bezel.metal.
enum WireBezelImage {
    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func render(height: CGFloat, wire: CGFloat, floor: Bool, tilt: CGPoint, scale: CGFloat) -> CGImage? {
        let h = Int((height * scale).rounded()), w = h + 2
        guard h > 4 else { return nil }
        let r = Float(h) / 2, a = Float(wire * scale) / 2, wireW = a * 2
        let tx = Float(tilt.x), ty = Float(tilt.y)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        // Light, normalised once.
        var l = SIMD3<Float>(-0.35 + tx * 1.2, -0.75 + ty * 1.2, 0.65)
        l /= (l * l).sum().squareRoot()
        var hv = l + SIMD3<Float>(0, 0, 1)
        hv /= (hv * hv).sum().squareRoot()
        for y in 0..<h {
            for x in 0..<w {
                let pxx = Float(x) + 0.5 - Float(w) / 2, pyy = Float(y) + 0.5 - r
                let qx = max(abs(pxx) - 1, 0), qy = pyy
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
