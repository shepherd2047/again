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
    /// The current-set card: dark satin metal with a crisp bevelled edge (a bright outer line, a dark
    /// line just inside it) and one shadow.
    func heroPlate(radius: CGFloat = 26) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape
                .fill(LinearGradient(colors: [dyn(0xF7F4EF, 0x282624), dyn(0xE6E1D9, 0x151413)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 10)
                .overlay { shape.inset(by: 1.5).strokeBorder(dyn(0x3C2814, 0x000000, 0.12, 0.7), lineWidth: 1) }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(stops: [.init(color: dyn(0xFFFFFF, 0xFFFFFF, 1, 0.85), location: 0),
                                               .init(color: dyn(0xD8D2C8, 0xFFFFFF, 1, 0.30), location: 0.3),
                                               .init(color: dyn(0xB8B2A8, 0xFFFFFF, 1, 0.16), location: 0.7),
                                               .init(color: dyn(0xFFFFFF, 0xFFFFFF, 1, 0.55), location: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.5)
                }
                .allowsHitTesting(false)
        }
    }

    /// A recessed window behind a polished chrome ring: a lip under it, the ring (bright bands top and
    /// bottom, a dark band through the middle), hard dark lines either side of the ring, and a faint
    /// reflection across the top of the window. All flat fills and strokes, no blur.
    func bezel<S: InsettableShape>(_ shape: S, ring: CGFloat = 5) -> some View {
        background {
            ZStack {
                shape.fill(dyn(0xFFFFFF, 0xFFFFFF, 0.9, 0.16)).offset(y: 1)
                shape.fill(LinearGradient(colors: [dyn(0xB9B3A9, 0x000000), dyn(0xD6D0C6, 0x151413)],
                                          startPoint: .top, endPoint: .bottom))
                shape.inset(by: ring)
                    .fill(LinearGradient(stops: [.init(color: dyn(0x3C2814, 0xFFFFFF, 0.22, 0.10), location: 0),
                                                 .init(color: .clear, location: 0.45)],
                                         startPoint: .top, endPoint: .bottom))
                shape.strokeBorder(
                    LinearGradient(stops: [.init(color: Color(UIColor(hex: 0x4A4744)), location: 0),
                                           .init(color: Color(UIColor(hex: 0xFFFFFF)), location: 0.10),
                                           .init(color: Color(UIColor(hex: 0xCFCBC5)), location: 0.26),
                                           .init(color: Color(UIColor(hex: 0x74706B)), location: 0.46),
                                           .init(color: Color(UIColor(hex: 0x2C2A28)), location: 0.60),
                                           .init(color: Color(UIColor(hex: 0x8F8B85)), location: 0.80),
                                           .init(color: Color(UIColor(hex: 0xF6F3EE)), location: 0.93),
                                           .init(color: Color(UIColor(hex: 0x5E5B57)), location: 1)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: ring)
                shape.strokeBorder(Color.black.opacity(0.8), lineWidth: 0.75)
                shape.inset(by: ring - 0.5).strokeBorder(Color.black.opacity(0.9), lineWidth: 1)
            }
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
