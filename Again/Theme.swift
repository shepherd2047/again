import SwiftUI
import UIKit

// "Everyday" style (values: design/everyday/implementation.md): white, ink blue text, one blue for actions,
// apricot for the set you are on. Flat surfaces, no shadows. SF Pro, tabular figures.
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
    static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        dynamic(UIColor(hex: light, alpha: alpha), UIColor(hex: dark, alpha: alpha))
    }

    static let againBackground = dynamic(0xFFFFFF, 0x111327)
    static let againInk = dynamic(0x101447, 0xF6F6FF)
    /// Secondary text.
    static let againMuted = dynamic(0x515778, 0xC0C3DF)
    /// Blue text and icons you press. In the dark it is too light to put white on: fills use `againFill`.
    static let againAccent = dynamic(0x2037DE, 0xAEBAFF)
    /// Text on `againAccent`.
    static let againOnAccent = dynamic(0xFFFFFF, 0x151833)
    /// Blue under white text: the primary button, the selected segment, ticks of logged sets.
    static let againFill = dynamic(0x2037DE, 0x354EE2)
    /// Text on `againFill`.
    static let againOnKnob = Color.white
    /// Lavender: icon discs, the rest bar, statistics, secondary buttons.
    static let againSoft = dynamic(0xEEEEFF, 0x242946)
    /// Sheets.
    static let againSheet = againBackground
    /// Row separators.
    static let againHairline = dynamic(0xE4E5F2, 0x383B57)
    /// Field borders.
    static let againFieldBorder = againHairline
    static let againTickMinor = dynamic(0xC9CBE0, 0x5A5E82)
    static let againTickMajor = dynamic(0x8387A6, 0x9A9EC0)
    /// Apricot: the current set and the PM badge, with its text, border and empty ring.
    static let againPeach = dynamic(0xFFEBDE, 0x43291F)
    static let againPeachInk = dynamic(0x8C421F, 0xFFCAA9)
    static let againPeachBorder = dynamic(0xAB4A16, 0xFFB17F)
    static let againPeachRing = againPeachBorder
    /// The empty ring of a set still to do.
    static let againTodoRing = againMuted
    static let againError = dynamic(0xB52636, 0xFF9B9B)
    static let againDestructive = dynamic(0xB52636, 0xAE2439)
    static let againDisabled = againMuted
}

/// Flat stand-ins for the parts that draw their own gradients (load drawings, fades under pinned bars).
enum Dial {
    static let wellTop = Color.againSoft
    static let wellBottom = Color.againSoft
    static let knobTop = Color.againAccent
    static let knobBottom = Color.againAccent
    static let ctaLabel = Color.againOnKnob
    static let bgBottom = Color.againBackground
}

// MARK: Fonts

/// The reader's text size and the width of the screen, kept current by RootView. Every design size goes
/// through here, and a view that used one draws again when it changes.
@Observable
final class ScreenFit {
    static let shared = ScreenFit()
    private(set) var factor: CGFloat = 1
    var width: CGFloat = 402

    func use(_ size: DynamicTypeSize) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let f = UIFontMetrics.default.scaledValue(for: 17, compatibleWith: traits) / 17
        if f != factor { factor = f }
    }

    /// Titles stop growing sooner, or one word would not fit a line.
    func size(_ s: CGFloat) -> CGFloat { s * (s > 24 ? min(factor, 1.5) : factor) }

    /// From here on rows put their second value on a line of its own.
    static var isLarge: Bool { shared.factor > 1.25 }
}

extension Font {
    /// Titles, big numerals, button labels: SF Pro at the design's size, scaled for the reader.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: ScreenFit.shared.size(size), weight: weight)
    }

    /// Everything else: body text regular, small text a little heavier.
    static func text(_ size: CGFloat, _ weight: Font.Weight? = nil) -> Font {
        .system(size: ScreenFit.shared.size(size), weight: weight ?? (size > 16 ? .regular : .medium))
    }

    /// Names and text buttons (the design's 600).
    static func strong(_ size: CGFloat) -> Font { .system(size: ScreenFit.shared.size(size), weight: .semibold) }

}

// MARK: Margins

enum Page {
    /// Left and right margin: narrower on a screen of 350 pt or less (display zoom on a small phone).
    static var margin: CGFloat { isNarrow ? 16 : 22 }
    static var isNarrow: Bool { ScreenFit.shared.width <= 350 }
}

// MARK: Surfaces

extension View {
    /// The screen background.
    func dialBackground() -> some View { background { Color.againBackground.ignoresSafeArea() } }

    /// Lavender surface that holds controls and read-only data.
    func well<S: InsettableShape>(_ shape: S) -> some View { surface(.well, shape) }

    /// Lavender surface you press: chips, small buttons, cards.
    func raised<S: InsettableShape>(_ shape: S) -> some View { surface(.raised, shape) }

    /// Blue: the selected option inside a well.
    func knob<S: InsettableShape>(_ shape: S) -> some View { surface(.knob, shape) }
}

/// The primary call to action fill.
struct CTAFill: View {
    var body: some View { SurfaceView(surface: .cta, shape: Capsule()) }
}
