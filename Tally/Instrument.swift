import SwiftUI
import UIKit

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

    /// The ruler window: a photographed chrome bezel around a recessed channel, stretched in the middle.
    func bezel() -> some View {
        background {
            Image("RulerBezel")
                .resizable(capInsets: EdgeInsets(top: 0, leading: 32, bottom: 0, trailing: 32), resizingMode: .stretch)
                .colorMultiply(Color(white: 0.84))
                .allowsHitTesting(false)
        }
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
