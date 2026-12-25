import SwiftUI

// The pictures of the "Edit set" panel: the barbell, whose plates can be tapped off, and a small drawing
// for every other kind of exercise.

private let steel = LinearGradient(colors: Color.againSteel, startPoint: .top, endPoint: .bottom)

/// One colour for the heavy plates; 2.5 and smaller keep their own pale ones, with an edge.
func plateColors(_ rank: Int) -> (fill: Color, text: Color) {
    rank < 5 ? Color.againPlateOne : Color.againPlates[rank]
}

func plateRank(_ weight: Double, _ unit: WeightUnit) -> Int {
    let specs = BarbellLoad.plates(unit)
    return specs.firstIndex { $0.weight == weight } ?? specs.count - 1
}

/// The bar seen from the front, the same plates on both ends, the heaviest next to the collars.
struct BarbellPicture: View {
    let plates: [Double]
    let unit: WeightUnit
    /// The plates are the nearest below a weight they can't make.
    let faded: Bool
    /// Nil: the drawing is one button, and a plate takes no tap of its own.
    let takeOff: ((Int) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var calm

    private struct Placed: Identifiable {
        let id: String
        let index: Int
        let weight: Double
        let rank: Int
        let x, width, height: CGFloat
        let side: CGFloat
    }

    private static let collar: CGFloat = 10

    /// The size of a full-height plate and of the sleeve, in a drawing this high.
    private static func sizes(_ h: CGFloat) -> (tall: CGFloat, bore: CGFloat) {
        let tall = max(20, min(h - 2, 190))
        return (tall, min(22, tall * 0.2))
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, cy = h / 2
            let end: CGFloat = 4, sleeve = w * 0.31, collar = Self.collar
            let (tall, bore) = Self.sizes(h), shaft = bore * 0.54
            let inner = end + sleeve + collar, span = w - 2 * inner
            ZStack {
                // The shaft with its knurling.
                part(w - 2 * inner + 2, shaft, 2).position(x: w / 2, y: cy)
                Knurling()
                    .frame(width: span, height: shaft)
                    .position(x: w / 2, y: cy)
                ForEach([-1.0, 1.0], id: \.self) { side in
                    let at = { (x: CGFloat) in side > 0 ? x : w - x }
                    part(sleeve + 1, bore, 4).position(x: at(w - end - sleeve / 2), y: cy)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.againSteel[2])
                        .frame(width: 5, height: bore)
                        .position(x: at(w - end - 2.5), y: cy)
                    part(collar, bore * 1.9, 3.5).position(x: at(w - inner + collar / 2), y: cy)
                }
                ForEach(placed(width: w, sleeve: sleeve, inner: inner, tall: tall)) { p in
                    plate(p)
                        .frame(width: p.width, height: p.height)
                        // A wider and taller target than the plate itself.
                        .frame(width: p.width + 1.5, height: h)
                        .contentShape(Rectangle())
                        .onTapGesture { takeOff?(p.index) }
                        .allowsHitTesting(takeOff != nil)
                        .position(x: p.x, y: cy)
                        .transition(.asymmetric(insertion: calm ? .opacity : .offset(x: p.side * 40).combined(with: .opacity),
                                                removal: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.25), value: plates)
        }
    }

    private func part(_ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius).fill(steel).frame(width: max(0, width), height: height)
    }

    private func placed(width: CGFloat, sleeve: CGFloat, inner: CGFloat, tall: CGFloat) -> [Placed] {
        let specs = BarbellLoad.plates(unit)
        let ranks = plates.map { p in specs.firstIndex { $0.weight == p } ?? specs.count - 1 }
        let natural = ranks.reduce(0) { $0 + specs[$1].thickness + 1.5 }
        let k = min(1, (sleeve - 7 - 2) / max(natural, 1))
        var out: [Placed] = [], x = inner + 1.5, seen: [Double: Int] = [:]
        for (i, p) in plates.enumerated() {
            let spec = specs[ranks[i]], w = spec.thickness * k
            let n = seen[p, default: 0]
            seen[p] = n + 1
            // The right side of the bar, outside the collar; mirrored for the left.
            let center = width - inner + Self.collar + (x - inner - 1.5) + w / 2
            for side in [-1.0, 1.0] {
                out.append(Placed(id: "\(side)-\(p)-\(n)", index: i, weight: p, rank: ranks[i],
                                  x: side > 0 ? center : width - center, width: w, height: tall * spec.diameter, side: side))
            }
            x += w + 1.5 * k
        }
        return out
    }

    private func plate(_ p: Placed) -> some View {
        let colors = plateColors(p.rank)
        let label = localNumbers(Fmt.number(p.weight))
        let turned = p.width < CGFloat(label.count) * 7.4 + 3
        let size = max(8, min(13, turned ? min(p.width * 0.8, p.height / CGFloat(label.count) * 1.5) : 13))
        let shape = RoundedRectangle(cornerRadius: min(6, p.width * 0.3))
        return shape.fill(colors.fill)
            .overlay { if p.rank >= 5 { shape.strokeBorder(Color.againMuted, lineWidth: 1) } }
            .overlay {
                Text(label)
                    .font(.system(size: size, weight: .heavy).monospacedDigit())
                    .foregroundStyle(colors.text)
                    .fixedSize()
                    .rotationEffect(.degrees(turned ? -90 : 0))
            }
            .opacity(faded ? 0.25 : 1)
    }

    /// Crossed lines where the hands go.
    private struct Knurling: View {
        var body: some View {
            Canvas { ctx, size in
                for (a, b) in [(0.07, 0.38), (0.47, 0.53), (0.62, 0.93)] {
                    var part = ctx
                    part.clip(to: Path(CGRect(x: size.width * a, y: 0, width: size.width * (b - a), height: size.height)))
                    var lines = Path()
                    for x in stride(from: size.width * a - size.height, to: size.width * b + size.height, by: 4) {
                        lines.move(to: CGPoint(x: x, y: 0))
                        lines.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        lines.move(to: CGPoint(x: x + size.height, y: 0))
                        lines.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    part.stroke(lines, with: .color(.againSteel[2]), lineWidth: 0.8)
                }
            }
        }
    }
}

/// Everything but the barbell, drawn on a 200 × 100 canvas and scaled to the room there is.
struct LoadPicture: View {
    let kind: PanelKind
    let unit: WeightUnit
    /// The weight, reps, seconds or distance as typed.
    let text: String
    /// Plates on the belt.
    var plates: [Double] = []
    /// The plates can't make the weight: the belt drawing fades, as the bar does.
    var faded = false
    var equipment: Equipment?
    var takeOff: ((Int) -> Void)?

    var body: some View {
        if kind == .number {
            Text(equipment?.rawValue ?? "")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.againMuted)
        } else {
            Canvas { ctx, size in
                let k = min(size.width / 200, size.height / 100)
                ctx.translateBy(x: (size.width - 200 * k) / 2, y: (size.height - 100 * k) / 2)
                ctx.scaleBy(x: k, y: k)
                draw(ctx)
            }
            .opacity(faded ? 0.25 : 1)
            .overlay { beltTargets }
        }
    }

    /// Where the belt's plates are on the canvas.
    private var beltPlates: [(rank: Int, rect: CGRect)] {
        let specs = BarbellLoad.plates(unit)
        let pitch = min(20, 190 / CGFloat(max(plates.count, 1)))
        return plates.enumerated().map { i, p in
            let rank = plateRank(p, unit)
            let x = 100 - CGFloat(plates.count) * pitch / 2 + CGFloat(i) * pitch
            return (rank, CGRect(x: x, y: 38, width: pitch - 2, height: 62 * (0.45 + 0.55 * specs[rank].diameter)))
        }
    }

    /// A tap on a belt plate takes that one off; the targets reach the bottom of the drawing.
    @ViewBuilder
    private var beltTargets: some View {
        if kind == .weighted, let takeOff {
            GeometryReader { g in
                let k = min(g.size.width / 200, g.size.height / 100)
                let x0 = (g.size.width - 200 * k) / 2, y0 = (g.size.height - 100 * k) / 2
                ForEach(Array(beltPlates.enumerated()), id: \.offset) { i, p in
                    Color.clear
                        .frame(width: (p.rect.width + 2) * k, height: 70 * k)
                        .contentShape(Rectangle())
                        .onTapGesture { takeOff(i) }
                        .position(x: x0 + p.rect.midX * k, y: y0 + 65 * k)
                }
            }
        }
    }

    private var shown: String { text.isEmpty ? "–" : localNumbers(text) }

    private func draw(_ ctx: GraphicsContext) {
        let main = Color.againPlateOne, dark = main.fill
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ c: Color) {
            ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(c))
        }
        func write(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ c: Color) {
            ctx.draw(Text(s).font(.system(size: size, weight: .heavy).monospacedDigit()).foregroundStyle(c),
                     at: CGPoint(x: x, y: y))
        }
        func line(_ points: [CGPoint], _ c: Color, _ width: CGFloat) {
            var p = Path()
            p.addLines(points)
            ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        switch kind {
        case .dumbbell:
            box(50, 45, 100, 10, 3, .againSteel[0])
            for x: CGFloat in [24, 138] { box(x + (x < 100 ? 0 : 24), 22, 14, 56, 6, dark) }
            box(40, 10, 30, 80, 8, main.fill)
            box(130, 10, 30, 80, 8, main.fill)
            let size: CGFloat = shown.count > 3 ? 11 : 15
            write(shown, 55, 50, size, main.text)
            write(shown, 145, 50, size, main.text)
        case .kettlebell:
            var handle = Path()
            handle.move(to: CGPoint(x: 76, y: 42))
            handle.addLine(to: CGPoint(x: 76, y: 20))
            handle.addCurve(to: CGPoint(x: 124, y: 20), control1: CGPoint(x: 76, y: 1), control2: CGPoint(x: 124, y: 1))
            handle.addLine(to: CGPoint(x: 124, y: 42))
            ctx.stroke(handle, with: .color(dark), lineWidth: 10)
            ctx.fill(Path(ellipseIn: CGRect(x: 66, y: 28, width: 68, height: 68)), with: .color(main.fill))
            write(shown, 100, 62, 19, main.text)
        case .machine, .cable, .assisted:
            box(62, 2, 5, 96, 2, .againSteel[2])
            box(133, 2, 5, 96, 2, .againSteel[2])
            for i in 0..<7 { box(68, 10 + CGFloat(i) * 13, 64, 11, 3, i < 4 ? main.fill : .againSoft) }
            box(126, 52, 30, 7, 3, Color.againPlates[5].fill)
            write((kind == .assisted && !text.isEmpty ? "−" : "") + shown, 30, 50, shown.count > 3 ? 15 : 20, .againInk)
            if kind == .cable {
                line([CGPoint(x: 100, y: 10), CGPoint(x: 100, y: 3), CGPoint(x: 170, y: 3), CGPoint(x: 170, y: 58)], dark, 3)
                box(156, 58, 28, 8, 4, dark)
            }
        case .weighted:
            box(40, 4, 120, 12, 6, dark)
            line([CGPoint(x: 80, y: 16), CGPoint(x: 100, y: 38), CGPoint(x: 120, y: 16)], .againSteel[2], 4)
            for (p, placed) in zip(plates, beltPlates) {
                let r = placed.rect, colors = plateColors(placed.rank)
                box(r.minX, r.minY, r.width, r.height, 5, colors.fill)
                if r.width >= 12 {
                    write(localNumbers(Fmt.number(p)), r.midX, r.midY, p.rounded() == p ? 10 : 7, colors.text)
                }
            }
            if plates.isEmpty { write((Double(text) ?? 0) > 0 ? "+\(shown)" : "Body weight", 100, 62, 16, .againMuted) }
        case .reps:
            let n = min(Int(text) ?? 0, 30)
            for i in 0..<n {
                let two = n > 15
                box(100 - CGFloat(min(n, 15)) * 6 + CGFloat(i % 15) * 12, two ? (i < 15 ? 8 : 46) : 22,
                    7, two ? 30 : 44, 3, Color.againPlates[5].fill)
            }
            write("Body weight", 100, 90, 11, .againMuted)
        case .duration:
            let ring = Path(ellipseIn: CGRect(x: 56, y: 6, width: 88, height: 88))
            ctx.stroke(ring, with: .color(.againSoft), lineWidth: 11)
            // Full at five minutes.
            var arc = Path()
            let part = min(1, Double(SetPanelState.seconds(text)) / 300)
            arc.addArc(center: CGPoint(x: 100, y: 50), radius: 44, startAngle: .degrees(-90),
                       endAngle: .degrees(-90 + 360 * part), clockwise: false)
            ctx.stroke(arc, with: .color(Color.againPlates[5].fill), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        case .distance:
            let track = Path(roundedRect: CGRect(x: 20, y: 16, width: 160, height: 68), cornerRadius: 34)
            ctx.stroke(track, with: .color(.againSoft), lineWidth: 13)
            ctx.stroke(track.trimmedPath(from: 0, to: 0.6), with: .color(main.fill),
                       style: StrokeStyle(lineWidth: 13, lineCap: .round))
            write("\(shown) \(unit.distanceLabel)", 100, 50, 16, .againInk)
        case .barbell, .number:
            break
        }
    }
}
