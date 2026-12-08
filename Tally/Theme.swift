import SwiftUI
import UIKit
import CoreText

// "Dial Warm" style (see design/dial-style.md, section W1): the screen is an instrument. Values sit in recessed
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
    static let tallyBackground = dynamic(0xEEE8DD, 0x0E0D0C)
    static let tallyInk = dynamic(0x1A1715, 0xF7F3EC)
    /// Text on an ink fill.
    static let tallyOnInk = dynamic(0xFBF7F0, 0x151312)
    /// Text on a knob: the knob is cream in dark mode, so its text is dark in both modes.
    static let tallyOnKnob = dynamic(0x1A1715, 0x151312)
    /// Secondary text ("sub"). Machined metal (Metal.swift) has greyer light surfaces and a sheen on dark ones,
    /// so sub is a step darker in light (was #6B655E) and a step lighter in dark (was #A59F96): its contrast
    /// on raised parts and wells stays at or above what it was on the flat Dial Warm surfaces.
    static let tallyMuted = dynamic(0x58524C, 0xADA79E)
    /// Row separators: ink at 8 %.
    static let tallyHairline = dynamic(UIColor(hex: 0x1A1715, alpha: 0.08), UIColor(hex: 0xF7F3EC, alpha: 0.08))
    /// Minor and major ruler ticks.
    static let tallyTickMinor = dynamic(UIColor(hex: 0x1A1715, alpha: 0.30), UIColor(hex: 0xF7F3EC, alpha: 0.30))
    static let tallyTickMajor = dynamic(UIColor(hex: 0x1A1715, alpha: 0.72), UIColor(hex: 0xF7F3EC, alpha: 0.72))
    /// Raised surface (top of its gradient).
    static let tallyCard = dynamic(0xFFFFFF, 0x2B2825)
    /// Recessed surface (flat stand-in for the well gradient).
    static let tallyField = dynamic(0xE4DCD0, 0x0E0D0C)
    static let tallyPad = dynamic(0xE4DCD0, 0x0E0D0C)
    static let tallyKey = dynamic(0xFFFFFF, 0x2B2825)
    /// Flat vermilion. Live things only; never the primary button.
    static let tallyAccent = dynamic(0xE63B1C, 0xFF4B2B)
    /// Text on the accent.
    static let tallyOnAccent = dynamic(0xFFFFFF, 0x151312)
    /// Checkmarks use the secondary colour; no green.
    static let tallyTick = tallyMuted
}

enum Dial {
    // Flat stand-ins for the metal surfaces (for strokes and fills that are not a full surface);
    // the surfaces themselves are drawn by MetalSurface in Metal.swift.
    static let wellTop = Color.dynamic(0xCCC6BC, 0x020202)
    static let wellBottom = Color.dynamic(0xDCD7CE, 0x0B0A09)
    static let raisedTop = Color.dynamic(0xFAF8F5, 0x2B2825)
    static let raisedBottom = Color.dynamic(0xE4E0D9, 0x1B1917)
    static let knobTop = Color.dynamic(0xFFFFFF, 0xFFFCF6)
    static let knobBottom = Color.dynamic(0xF3F2EE, 0xDED6CA)
    static let ctaTop = Color.dynamic(0x3A3531, 0xFFFDF8)
    static let ctaBottom = Color.dynamic(0x151210, 0xE4DCCF)
    static let ctaLabel = Color.dynamic(0xFBF7F0, 0x151312)
    static let heroTop = Color.dynamic(0x3D3833, 0xFFFFFF)
    static let heroBottom = Color.dynamic(0x14110F, 0xCFC7BB)
    static let bgTop = Color.dynamic(0xFFFFFF, 0x2B2723)
    static let bgMid = Color.dynamic(0xF6F1E8, 0x151312)
    static let bgBottom = Color.dynamic(0xEEE8DD, 0x0E0D0C)
    static let highlight = Color.dynamic(UIColor(white: 1, alpha: 1), UIColor(white: 1, alpha: 0.09))
    static let shadow = Color.dynamic(UIColor(hex: 0x3A2A10, alpha: 0.08), UIColor(white: 0, alpha: 0.5))
    static let wellEdge = Color.dynamic(UIColor(white: 1, alpha: 0.9), UIColor(white: 1, alpha: 0.07))
    static let wellInner = Color.dynamic(UIColor(hex: 0x3A2A10, alpha: 0.22), UIColor(white: 0, alpha: 0.85))

    /// The vertical gradient used for big numerals.
    static let heroFill = LinearGradient(colors: [heroTop, heroBottom], startPoint: .top, endPoint: .bottom)
}

// MARK: Fonts

/// Funnel Display and Funnel Sans (SIL OFL 1.1, from github.com/google/fonts; licences in Tally/Fonts).
/// Both are variable fonts with one `wght` axis (300 to 800, default Light), registered for the
/// process on first use. The weight is set on the axis directly, because `.weight()` on a custom
/// font does not reliably move a variable font off its default instance.
enum Funnel {
    /// PostScript names of the registered fonts, or nil when the file is missing (falls back to SF Pro).
    static let display: String? = register("FunnelDisplay-Variable")
    static let text: String? = register("FunnelSans-Variable")

    private static func register(_ file: String) -> String? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "ttf")
                ?? Bundle.main.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts"),
              let provider = CGDataProvider(url: url as CFURL),
              let cgFont = CGFont(provider),
              let cfName = cgFont.postScriptName else { return nil }
        let name = cfName as String
        // Fails harmlessly if the font is already registered.
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return UIFont(name: name, size: 12) == nil ? nil : name
    }

    private static func axisValue(_ w: Font.Weight) -> CGFloat {
        switch w {
        case .ultraLight, .thin, .light: 300
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy, .black: 800
        default: 400
        }
    }

    static func font(_ postScriptName: String, size: CGFloat, weight: Font.Weight) -> Font {
        let wghtAxis = 0x7767_6874  // 'wght'
        let attributes: [CFString: Any] = [
            kCTFontNameAttribute: postScriptName,
            kCTFontVariationAttribute: [NSNumber(value: wghtAxis): NSNumber(value: Double(axisValue(weight)))],
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
    }
}

extension Font {
    /// Titles, big numerals, CTA labels. Funnel Display if bundled, else SF Pro.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        if let name = Funnel.display { return Funnel.font(name, size: size, weight: weight) }
        return .system(size: size, weight: weight)
    }

    /// Everything else. Funnel Sans if bundled, else SF Pro.
    static func text(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        if let name = Funnel.text { return Funnel.font(name, size: size, weight: weight) }
        return .system(size: size, weight: weight)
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

    // Rule: only instruments (the weight ruler, the chosen reps key) wear the polished wire bezel.
    // Cards, wells, chips and knobs are plain surfaces: one fill and one hairline, no metal.

    /// Recessed well: holds read-only data. A darker fill and a hairline.
    func well<S: InsettableShape>(_ shape: S) -> some View {
        background { PlainSurface(shape: shape, top: 0x0C0B0B, bottom: 0x0C0B0B, edge: 0.06).allowsHitTesting(false) }
            .environment(\.colorScheme, .dark)
    }

    /// Raised surface: cards, chips, small buttons. A flat dark fill and a hairline.
    func raised<S: InsettableShape>(_ shape: S) -> some View {
        background {
            if shape is RoundedRectangle {
                PlainSurface(shape: shape, top: 0x1D1C1B, bottom: 0x1A1918, edge: 0.08).allowsHitTesting(false)
            } else {
                PlainSurface(shape: shape, top: 0x2E2D2C, bottom: 0x262524, edge: 0.10).allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    /// Cream knob: the selected value inside a well.
    func knob<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(LinearGradient(colors: [Color(UIColor(hex: 0xF4EFE5)), Color(UIColor(hex: 0xE2DBCD))],
                                      startPoint: .top, endPoint: .bottom))
                .allowsHitTesting(false)
        }
    }

    /// A group of rows. No card: the rows sit on the ground, separated by hairlines, and line up with
    /// the section title above them. Cards are for the one thing in focus, not for every list.
    func listGroup() -> some View { padding(.horizontal, -12) }

    /// Legacy name kept for older call sites: a raised card with 24 pt corners.
    func card() -> some View { raised(RoundedRectangle(cornerRadius: 24, style: .continuous)) }
}

/// The primary call to action fill: cream metal in dark, dark metal in light. Neutral shadow, no glow.
struct CTAFill: View {
    var body: some View { MetalView(surface: .cta, shape: Capsule()) }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text(15, .semibold))
            .foregroundStyle(Dial.ctaLabel)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background { CTAFill() }
            .offset(y: configuration.isPressed ? 1 : 0)
            .environment(\.metalPressed, configuration.isPressed)
    }
}


/// A plain surface: one fill, one hairline. No metal, no bezel.
struct PlainSurface<S: InsettableShape>: View {
    let shape: S
    let top: UInt32
    let bottom: UInt32
    let edge: Double

    var body: some View {
        shape.fill(LinearGradient(colors: [Color(UIColor(hex: top)), Color(UIColor(hex: bottom))],
                                  startPoint: .top, endPoint: .bottom))
            .overlay { shape.strokeBorder(Color.white.opacity(edge), lineWidth: 1) }
    }
}
