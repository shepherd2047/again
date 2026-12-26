import SwiftUI

// The pictures of the opened set: the barbell, whose plates can be tapped off, and a small drawing
// for every other kind of exercise.

func plateRank(_ weight: Double, _ unit: WeightUnit) -> Int {
    let specs = BarbellLoad.plates(unit)
    return specs.firstIndex { $0.weight == weight } ?? specs.count - 1
}

/// Where the parts of the barbell sit, for a drawing of this width.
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

    static let height: CGFloat = 84, tall: CGFloat = 82, gap: CGFloat = 2
    static let collar = CGSize(width: 5, height: 24), bar: CGFloat = 6
    private static let heights: [CGFloat] = [1, 0.88, 0.78, 0.69, 0.61, 0.44, 0.36]
    private static let widths: [CGFloat] = [24, 23, 22, 21, 19, 16, 16]

    let grip: CGFloat
    /// The room for plates on one side.
    let room: CGFloat
    let plates: [Plate]

    init(plates weights: [Double], unit: WeightUnit, width: CGFloat) {
        grip = width * 0.3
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
                Rectangle().fill(Color.againBar)
                    .frame(width: w, height: BarGeometry.bar)
                    .position(x: w / 2, y: cy)
                ForEach([-1.0, 1.0], id: \.self) { side in
                    RoundedRectangle(cornerRadius: BarGeometry.collar.width / 4).fill(Color.againBar)
                        .frame(width: BarGeometry.collar.width, height: BarGeometry.collar.height)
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
        }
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

    /// Solid, the size and the number tell them apart. A number too wide for its plate stands on end.
    private func plate(_ p: BarGeometry.Plate) -> some View {
        let label = localNumbers(Fmt.number(p.weight))
        var size: CGFloat = p.rank >= 5 ? 9 : p.rank == 4 ? 13 : 14
        let turned = CGFloat(label.count) * size * 0.6 > p.width
        if turned { size = max(8, min(size, p.width * 0.7)) }
        return RoundedRectangle(cornerRadius: p.width / 4).fill(Color.againAccent)
            .overlay {
                Text(label)
                    .font(.system(size: size, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.againSetPanel)
                    .fixedSize()
                    .rotationEffect(.degrees(turned ? -90 : 0))
            }
    }
}

/// The dumbbells, or the belt with its plates, flat like the barbell: drawn on a 200 × 100 canvas and
/// scaled to the room there is.
struct LoadPicture: View {
    let kind: PanelKind
    let unit: WeightUnit
    /// The weight as typed.
    let text: String
    /// Plates on the belt.
    var plates: [Double] = []
    /// The plates can't make the weight: the belt drawing fades, as the bar does.
    var faded = false
    var takeOff: ((Int) -> Void)?

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / 200, size.height / 100)
            ctx.translateBy(x: (size.width - 200 * k) / 2, y: (size.height - 100 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            draw(ctx)
        }
        .opacity(faded ? 0.25 : 1)
        .overlay { beltTargets }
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
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
            ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: min(w, h) / 4), with: .color(c))
        }
        func write(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ c: Color) {
            ctx.draw(Text(s).font(.system(size: size, weight: .bold).monospacedDigit()).foregroundStyle(c),
                     at: CGPoint(x: x, y: y))
        }
        switch kind {
        case .dumbbell:
            for x: CGFloat in [22, 118] {
                box(x, 46, 60, 8, .againBar)
                box(x, 22, 12, 56, .againAccent)
                box(x + 48, 22, 12, 56, .againAccent)
                box(x + 14, 4, 32, 92, .againAccent)
                write(shown, x + 30, 50, shown.count > 3 ? 12 : 17, .againSetPanel)
            }
        case .weighted:
            box(40, 8, 120, 8, .againBar)
            var chain = Path()
            chain.addLines([CGPoint(x: 80, y: 16), CGPoint(x: 100, y: 38), CGPoint(x: 120, y: 16)])
            ctx.stroke(chain, with: .color(.againBar), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            for (p, placed) in zip(plates, beltPlates) {
                let r = placed.rect
                box(r.minX, r.minY, r.width, r.height, .againAccent)
                if r.width >= 12 {
                    write(localNumbers(Fmt.number(p)), r.midX, r.midY, p.rounded() == p ? 10 : 7, .againSetPanel)
                }
            }
            if plates.isEmpty { write((Double(text) ?? 0) > 0 ? "+\(shown)" : "Body weight", 100, 66, 18, .againMuted) }
        default:
            // The other kinds have no picture.
            break
        }
    }
}
