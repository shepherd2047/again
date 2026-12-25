import SwiftUI

/// The Progress chart (design P01-P03, G01-G11): sessions evenly spaced in order, three guide lines,
/// the selected point large on apricot. Tap or drag picks the nearest session.
struct TrendChart: View {
    let title: String
    let trend: ProgressTrend
    let onSelect: (UUID) -> Void

    /// The design's drawing area; everything scales from it.
    private static let size = CGSize(width: 350, height: 154)

    var body: some View {
        let points = trend.points
        let picked = points.firstIndex { $0.id == trend.selected?.id }
        Color.clear
            .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    let k = g.size.width / Self.size.width
                    let xs = Self.xs(points.count).map { $0 * k }
                    Canvas { ctx, _ in draw(ctx, k: k, xs: xs, picked: picked) }
                        .contentShape(Rectangle())
                        .onTapGesture { pick($0.x, xs) }
                        // Beside the page's own scrolling: a mostly vertical drag is a scroll.
                        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { d in
                            if abs(d.translation.width) > abs(d.translation.height) { pick(d.location.x, xs) }
                        })
                }
            }
            .sensoryFeedback(.selection, trigger: trend.selected?.id)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityValue(trend.selected.map { "\($0.fullLabel), \(trend.valueText($0) ?? "")" } ?? "")
            .accessibilityHint(points.count > 1 ? "Swipe up or down for another session" : "")
            .accessibilityAdjustableAction { way in
                guard let i = picked else { return }
                let j = way == .increment ? i + 1 : i - 1
                if points.indices.contains(j) { onSelect(points[j].id) }
            }
    }

    private static func xs(_ n: Int) -> [Double] {
        n == 1 ? [183] : (0..<n).map { 54 + 258 * Double($0) / Double(n - 1) }
    }

    private func pick(_ x: Double, _ xs: [Double]) {
        guard let i = ProgressTrend.nearest(x, in: xs), trend.points[i].id != trend.selected?.id else { return }
        onSelect(trend.points[i].id)
    }

    private func draw(_ ctx: GraphicsContext, k: CGFloat, xs: [Double], picked: Int?) {
        let points = trend.points
        let ticks = ProgressTrend.axis(points.compactMap(\.value))
        guard ticks.count == 3 else { return }
        for (i, v) in ticks.enumerated() {
            let y = (114 - CGFloat(i) * 50) * k
            var line = Path()
            line.move(to: CGPoint(x: 46 * k, y: y))
            line.addLine(to: CGPoint(x: 340 * k, y: y))
            ctx.stroke(line, with: .color(.tallyHairline), lineWidth: 1)
            ctx.draw(label(trend.metric.tick(v)), at: CGPoint(x: 0, y: y), anchor: .leading)
        }

        let at = zip(xs, points).map { x, p in
            CGPoint(x: x, y: (114 - ((p.value ?? 0) - ticks[0]) / (ticks[1] - ticks[0]) * 50) * k)
        }
        var line = Path()
        line.addLines(at)
        ctx.stroke(line, with: .color(.tallyAccent), style: StrokeStyle(lineWidth: 3 * k, lineCap: .round, lineJoin: .round))
        func dot(_ i: Int, _ r: CGFloat, _ fill: Color) {
            let c = Path(ellipseIn: CGRect(x: at[i].x - r * k, y: at[i].y - r * k, width: 2 * r * k, height: 2 * r * k))
            ctx.fill(c, with: .color(fill))
            ctx.stroke(c, with: .color(.tallyAccent), lineWidth: 3 * k)
        }
        // Rings only while they stay apart; a long history is a plain line.
        if at.count < 2 || at[1].x - at[0].x >= 12 { for i in at.indices where i != picked { dot(i, 4, .tallyBackground) } }
        if let picked { dot(picked, 9, .tallyPeach) }

        let texts = points.map { ctx.resolve(label($0.label)) }
        let widths = texts.map { Double($0.measure(in: CGSize(width: 200, height: 40)).width) }
        // Kept inside the chart at both ends.
        let centers = zip(xs, widths).map { min(max($0, $1 / 2), 350 * k - $1 / 2) }
        for i in ProgressTrend.visibleLabels(centers: centers, widths: widths, selected: picked) {
            ctx.draw(texts[i], at: CGPoint(x: centers[i], y: 140 * k))
        }
    }

    private func label(_ s: String) -> Text {
        // The drawing keeps its size, so its labels stop growing where they would run into the line.
        // The same values stand above and below it in the full text size.
        Text(s).font(.system(size: 12 * min(ScreenFit.shared.factor, 1.4)).monospacedDigit()).foregroundStyle(Color.tallyMuted)
    }
}
