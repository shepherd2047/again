import SwiftUI
import UIKit

// "Dial" style (see dial-style.md): the screen is an instrument. Values sit in recessed
// wells, things you press are raised, one accent colour for live things only.
// All colours, fonts and surfaces live here so the style can change in one place.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    fileprivate static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    fileprivate static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        dynamic(UIColor(hex: light, alpha: alpha), UIColor(hex: dark, alpha: alpha))
    }

    /// Flat base colour (the bottom of the background gradient); used behind pinned bars.
    static let tallyBackground = dynamic(0xECEAE4, 0x0B0C0E)
    static let tallyInk = dynamic(0x141517, 0xF4F3EF)
    /// Text on an ink fill.
    static let tallyOnInk = dynamic(0xF6F5F1, 0x12140A)
    /// Secondary text ("sub").
    static let tallyMuted = dynamic(0x63656B, 0x9A9CA3)
    /// Row separators: ink at 8 %.
    static let tallyHairline = dynamic(UIColor(hex: 0x141517, alpha: 0.08), UIColor(hex: 0xF4F3EF, alpha: 0.08))
    /// Minor and major ruler ticks.
    static let tallyTickMinor = dynamic(UIColor(hex: 0x141517, alpha: 0.30), UIColor(hex: 0xF4F3EF, alpha: 0.30))
    static let tallyTickMajor = dynamic(UIColor(hex: 0x141517, alpha: 0.70), UIColor(hex: 0xF4F3EF, alpha: 0.70))
    /// Raised surface (top of its gradient).
    static let tallyCard = dynamic(0xFFFFFF, 0x24272C)
    /// Recessed surface (flat stand-in for the well gradient).
    static let tallyField = dynamic(0xE3E0D9, 0x0B0C0E)
    static let tallyPad = dynamic(0xE3E0D9, 0x0B0C0E)
    static let tallyKey = dynamic(0xFFFFFF, 0x24272C)
    /// Lime in dark, orange-red in light. Live things only.
    static let tallyAccent = dynamic(0xE0470B, 0xD6F34A)
    /// Text on the accent (dark-mode CTA label).
    static let tallyOnAccent = dynamic(0xF6F5F1, 0x12140A)
    /// Checkmarks use the secondary colour; no green.
    static let tallyTick = tallyMuted
}

enum Dial {
    static let wellTop = Color.dynamic(0xDDDAD3, 0x060607)
    static let wellBottom = Color.dynamic(0xE9E7E1, 0x101114)
    static let raisedTop = Color.dynamic(0xFFFFFF, 0x24272C)
    static let raisedBottom = Color.dynamic(0xF8F7F4, 0x191B1F)
    static let knobTop = Color.dynamic(0xFFFFFF, 0x3B3F46)
    static let knobBottom = Color.dynamic(0xF3F2EE, 0x23262B)
    static let ctaTop = Color.dynamic(0x34373C, 0xE6FA78)
    static let ctaBottom = Color.dynamic(0x111214, 0xCBE83C)
    static let ctaLabel = Color.dynamic(0xF6F5F1, 0x12140A)
    static let heroTop = Color.dynamic(0x3A3C41, 0xFFFFFF)
    static let heroBottom = Color.dynamic(0x0E0F11, 0xA9AAA6)
    static let bgTop = Color.dynamic(0xFFFFFF, 0x22252B)
    static let bgMid = Color.dynamic(0xF4F2ED, 0x111215)
    static let bgBottom = Color.dynamic(0xECEAE4, 0x0B0C0E)
    static let highlight = Color.dynamic(UIColor(white: 1, alpha: 1), UIColor(white: 1, alpha: 0.09))
    static let shadow = Color.dynamic(UIColor(hex: 0x3A2A10, alpha: 0.08), UIColor(white: 0, alpha: 0.5))
    static let wellEdge = Color.dynamic(UIColor(white: 1, alpha: 0.9), UIColor(white: 1, alpha: 0.07))
    static let wellInner = Color.dynamic(UIColor(hex: 0x3A2A10, alpha: 0.22), UIColor(white: 0, alpha: 0.85))

    /// The vertical gradient used for big numerals.
    static let heroFill = LinearGradient(colors: [heroTop, heroBottom], startPoint: .top, endPoint: .bottom)
}

// MARK: Fonts

extension Font {
    private static let hasDisplay = UIFont.familyNames.contains("Funnel Display")
    private static let hasText = UIFont.familyNames.contains("Funnel Sans")

    /// Titles, big numerals, CTA labels. Funnel Display if bundled, else SF Pro.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        hasDisplay ? .custom("Funnel Display", size: size).weight(weight) : .system(size: size, weight: weight)
    }

    /// Everything else. Funnel Sans if bundled, else SF Pro.
    static func text(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        hasText ? .custom("Funnel Sans", size: size).weight(weight) : .system(size: size, weight: weight)
    }

    /// Tabular figures for numbers.
    static func num(_ style: Font.TextStyle, _ weight: Font.Weight = .semibold) -> Font {
        .system(style).weight(weight).monospacedDigit()
    }
}

// MARK: Surfaces

struct DialBackground: View {
    var body: some View {
        GeometryReader { g in
            RadialGradient(stops: [.init(color: Dial.bgTop, location: 0),
                                   .init(color: Dial.bgMid, location: 0.55),
                                   .init(color: Dial.bgBottom, location: 1)],
                           center: .top, startRadius: 0, endRadius: max(g.size.height, 600) * 0.95)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// The Dial screen background (radial gradient from top centre).
    func dialBackground() -> some View { background { DialBackground() } }

    /// Recessed well: holds dials and read-only data.
    func well<S: InsettableShape>(_ shape: S) -> some View {
        background {
            ZStack {
                shape.fill(LinearGradient(colors: [Dial.wellTop, Dial.wellBottom], startPoint: .top, endPoint: .bottom))
                // inner shadow
                shape.strokeBorder(Dial.wellInner, lineWidth: 6).blur(radius: 5).offset(y: 2).clipShape(shape)
                shape.strokeBorder(Color.tallyHairline.opacity(0.5), lineWidth: 1)
            }
            .overlay(alignment: .bottom) {
                shape.strokeBorder(Dial.wellEdge, lineWidth: 1).mask(
                    LinearGradient(colors: [.clear, .clear, .black], startPoint: .top, endPoint: .bottom))
                    .offset(y: 1)
            }
        }
    }

    /// Raised surface: chips, small buttons, cards.
    func raised<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(LinearGradient(colors: [Dial.raisedTop, Dial.raisedBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(Dial.highlight, lineWidth: 1).mask(
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center)))
                .shadow(color: Dial.shadow, radius: 1, y: 1)
                .shadow(color: Dial.shadow.opacity(0.6), radius: 8, y: 6)
        }
    }

    /// Knob: the selected value inside a well.
    func knob<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(LinearGradient(colors: [Dial.knobTop, Dial.knobBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(Dial.highlight.opacity(1.5), lineWidth: 1).mask(
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center)))
                .shadow(color: Dial.shadow.opacity(1.2), radius: 2, y: 2)
                .shadow(color: Dial.shadow, radius: 9, y: 8)
        }
    }

    /// Legacy name kept for older call sites: a raised card with 24 pt corners.
    func card() -> some View { raised(RoundedRectangle(cornerRadius: 24, style: .continuous)) }
}

/// The primary call to action fill: lime in dark (with glow), ink in light.
struct CTAFill: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [Dial.ctaTop, Dial.ctaBottom], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().strokeBorder(Color.white.opacity(scheme == .dark ? 0.6 : 0.22), lineWidth: 1)
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center)))
            .shadow(color: scheme == .dark ? Color.tallyAccent.opacity(0.2) : Dial.shadow,
                    radius: scheme == .dark ? 16 : 8, y: scheme == .dark ? 12 : 6)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text(15, .semibold))
            .foregroundStyle(Dial.ctaLabel)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background { CTAFill() }
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

let ciAnnotationSelfTest: Int = "deliberate compile error, reverted in the next commit"
