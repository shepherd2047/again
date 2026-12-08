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
    /// The current-set card: dark satin metal, a crisp bevelled edge, one shadow.
    func heroPlate(radius: CGFloat = 26) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape
                .fill(LinearGradient(colors: [dyn(0xF7F4EF, 0x2A2826), dyn(0xE6E1D9, 0x191817)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(stops: [.init(color: dyn(0xFFFFFF, 0xFFFFFF, 1, 0.55), location: 0),
                                               .init(color: dyn(0xFFFFFF, 0xFFFFFF, 0.6, 0.10), location: 0.35),
                                               .init(color: dyn(0x3C2814, 0x000000, 0.25, 0.55), location: 0.7),
                                               .init(color: dyn(0xFFFFFF, 0xFFFFFF, 0.9, 0.28), location: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.2)
                }
                .allowsHitTesting(false)
        }
    }

    /// A recessed window with a polished metal ring: dark floor, bright ring, dark inner line.
    func bezel<S: InsettableShape>(_ shape: S, ring: CGFloat = 2.5) -> some View {
        background {
            ZStack {
                shape.fill(LinearGradient(colors: [dyn(0xCFC9BF, 0x040404), dyn(0xDFDAD1, 0x100F0E)],
                                          startPoint: .top, endPoint: .bottom))
                shape.inset(by: ring).strokeBorder(dyn(0x3C2814, 0x000000, 0.35, 0.9), lineWidth: 1)
                shape.strokeBorder(
                    LinearGradient(stops: [.init(color: dyn(0x9A958E, 0x8E8A84), location: 0),
                                           .init(color: dyn(0xFFFFFF, 0xF2EFEA), location: 0.22),
                                           .init(color: dyn(0xB5B0A8, 0x6B6762), location: 0.5),
                                           .init(color: dyn(0x8A857E, 0x33312F), location: 0.78),
                                           .init(color: dyn(0xE8E4DD, 0xB0ACA6), location: 1)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: ring)
            }
            .allowsHitTesting(false)
        }
    }

    /// Liquid Glass behind a floating control (iOS 26), or a thin material on older systems.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                glassEffect(.regular.interactive(), in: shape)
            }
        } else {
            background {
                if let tint {
                    shape.fill(tint)
                } else {
                    shape.fill(.ultraThinMaterial)
                }
            }
            .overlay { shape.stroke(Color.white.opacity(0.14), lineWidth: 1) }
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
