import SwiftUI

// The pictures of the opened set: the barbell, whose plates can be tapped off, and a small drawing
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

/// Where the parts of the barbell sit, for a drawing of this width (design a-spec "Barbell").
struct BarGeometry: Equatable {
    struct Plate: Equatable {
        /// Place in the side's list, heaviest (0) next to the collar.
        var index: Int
        var weight: Double
        var rank: Int
        /// From the collar outwards to the plate's inner face.
        var offset: CGFloat
        var width: CGFloat
        var height: CGFloat
    }

    static let height: CGFloat = 86, tall: CGFloat = 82, gap: CGFloat = 1
    static let collar = CGSize(width: 7, height: 26), sleeve: CGFloat = 14
    private static let heights: [CGFloat] = [1, 0.86, 0.72, 0.58, 0.48, 0.39, 0.33]
    private static let widths: [CGFloat] = [24, 23, 22, 21, 18, 19, 22]

    let grip: CGFloat
    /// The room for plates on one side.
    let room: CGFloat
    let plates: [Plate]

    init(plates weights: [Double], unit: WeightUnit, width: CGFloat) {
        grip = width * 0.18
        room = max(0, (width - grip) / 2 - Self.collar.width)
        let ranks = weights.map { plateRank($0, unit) }
        let wide = ranks.map { Self.widths[min($0, Self.widths.count - 1)] }
        let gaps = CGFloat(max(0, weights.count - 1)) * Self.gap
        let total = wide.reduce(0, +)
        // Narrower only when a side does not fit.
        let k = total + gaps > room ? max(0, room - gaps) / max(total, 1) : 1
        var x: CGFloat = 0, out: [Plate] = []
        for (i, w) in weights.enumerated() {
            let h = max(24, Self.tall * Self.heights[min(ranks[i], Self.heights.count - 1)])
            out.append(Plate(index: i, weight: w, rank: ranks[i], offset: x, width: wide[i] * k, height: h))
            x += wide[i] * k + Self.gap
        }
        plates = out
    }

    /// The centre of a plate on the right half, from the left edge of the drawing.
    func centre(_ p: Plate, width: CGFloat) -> CGFloat { width / 2 + grip / 2 + Self.collar.width + p.offset + p.width / 2 }
}

/// The bar seen from the front, the same plates on both ends, the heaviest next to the collars.
struct BarbellPicture: View {
    let plates: [Double]
    let unit: WeightUnit
    /// The weight is not what the plates make: the drawing steps back.
    var faded = false
    /// Strong colours while the plates are being changed.
    var full = false
    /// Nil: the drawing is one button, and a plate takes no tap of its own.
    var takeOff: ((Int) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var calm

    private struct Placed: Identifiable {
        let id: String
        let plate: BarGeometry.Plate
        let x: CGFloat
        let side: CGFloat
    }

    /// A run of equal plates on one side shares one touch area.
    private struct Target: Identifiable {
        let id: String
        let index: Int
        let x, width: CGFloat
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, cy = g.size.height / 2
            let geo = BarGeometry(plates: plates, unit: unit, width: w)
            ZStack {
                part(w, BarGeometry.sleeve, 3).position(x: w / 2, y: cy)
                Knurling()
                    .frame(width: max(0, geo.grip - 8), height: 10)
                    .position(x: w / 2, y: cy)
                ForEach([-1.0, 1.0], id: \.self) { side in
                    part(BarGeometry.collar.width, BarGeometry.collar.height, 2.5)
                        .position(x: w / 2 + side * (geo.grip / 2 + BarGeometry.collar.width / 2), y: cy)
                }
                ForEach(placed(geo, width: w)) { p in
                    plate(p.plate)
                        .frame(width: p.plate.width, height: p.plate.height)
                        .position(x: p.x, y: cy)
                        .transition(calm ? .identity : .asymmetric(insertion: .offset(x: p.side * 28).combined(with: .opacity),
                                                                  removal: .opacity))
                }
                if let takeOff {
                    ForEach(targets(geo, width: w)) { t in
                        Color.clear
                            .frame(width: t.width, height: g.size.height)
                            .contentShape(Rectangle())
                            .onTapGesture { takeOff(t.index) }
                            .position(x: t.x, y: cy)
                    }
                }
            }
            .opacity(faded ? 0.22 : 1)
            .animation(calm ? nil : .easeOut(duration: 0.28), value: plates)
            .animation(calm ? nil : .easeInOut(duration: 0.4), value: full)
        }
    }

    private func part(_ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return shape.fill(steel).overlay { shape.strokeBorder(Color.againSteelEdge, lineWidth: 1) }
            .frame(width: max(0, width), height: height)
    }

    private func placed(_ geo: BarGeometry, width: CGFloat) -> [Placed] {
        var seen: [Double: Int] = [:], out: [Placed] = []
        for p in geo.plates {
            let n = seen[p.weight, default: 0]
            seen[p.weight] = n + 1
            let x = geo.centre(p, width: width)
            for side in [-1.0, 1.0] {
                out.append(Placed(id: "\(side)-\(p.weight)-\(n)", plate: p, x: side > 0 ? x : width - x, side: side))
            }
        }
        return out
    }

    private func targets(_ geo: BarGeometry, width: CGFloat) -> [Target] {
        var runs: [[BarGeometry.Plate]] = []
        for p in geo.plates {
            if runs.last?.last?.weight == p.weight { runs[runs.count - 1].append(p) } else { runs.append([p]) }
        }
        var out: [Target] = [], from = width / 2 + geo.grip / 2
        for (i, run) in runs.enumerated() {
            guard let first = run.first, let last = run.last else { continue }
            let start = geo.centre(first, width: width) - first.width / 2
            let end = geo.centre(last, width: width) + last.width / 2
            let x = max(from, start)
            // At least 48 wide where the next run leaves room.
            let most = i + 1 < runs.count ? end : width
            let w = min(max(48, end - start), max(0, most - x))
            from = x + w
            for side in [-1.0, 1.0] {
                let centre = x + w / 2
                out.append(Target(id: "\(side)-\(i)", index: last.index, x: side > 0 ? centre : width - centre, width: w))
            }
        }
        return out
    }

    private func plate(_ p: BarGeometry.Plate) -> some View {
        let pale = p.rank >= 5
        let rest: (fill: Color, text: Color, edge: Color) = !pale ? Color.againPlateRest
            : (p.rank == 5 ? Color.againPlateRest25 : Color.againPlateRest125, Color.againPlateRestPale.text, Color.againPlateRestPale.edge)
        let colors = plateColors(p.rank)
        let fill = full ? colors.fill : rest.fill
        let text = full ? colors.text : rest.text
        let edge = !full ? rest.edge : pale ? Color.againPlateEdge.pale : Color.againPlateEdge.full
        let label = localNumbers(Fmt.number(p.weight))
        let turned = p.width < CGFloat(label.count) * 6.4 + 1
        let shape = RoundedRectangle(cornerRadius: min(5, p.width * 0.3))
        return shape.fill(fill)
            .overlay { shape.strokeBorder(edge, lineWidth: 1) }
            .overlay {
                Text(label)
                    .font(.system(size: turned ? max(9, min(15, p.width * 0.8)) : (label.count > 2 ? 11 : 15), weight: .heavy).monospacedDigit())
                    .foregroundStyle(text)
                    .fixedSize()
                    .rotationEffect(.degrees(turned || p.width < 10 ? -90 : 0))
            }
    }

    /// Crossed lines where the hands go.
    private struct Knurling: View {
        var body: some View {
            Canvas { ctx, size in
                var lines = Path()
                for x in stride(from: -size.height, to: size.width + size.height, by: 4) {
                    lines.move(to: CGPoint(x: x, y: 0))
                    lines.addLine(to: CGPoint(x: x + size.height, y: size.height))
                    lines.move(to: CGPoint(x: x + size.height, y: 0))
                    lines.addLine(to: CGPoint(x: x, y: size.height))
                }
                ctx.clip(to: Path(CGRect(origin: .zero, size: size)))
                ctx.stroke(lines, with: .color(.againSteel[2]), lineWidth: 0.8)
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
