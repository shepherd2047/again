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

    /// Dark is "Soft dusk". Content of a sheet is at the elevated level: there the two surfaces are a step lighter.
    private static func surface(_ light: UInt32, dark: UInt32, sheet: UInt32) -> Color {
        Color(UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return UIColor(hex: light) }
            return UIColor(hex: traits.userInterfaceLevel == .elevated ? sheet : dark)
        })
    }

    static let againBackground = surface(0xFFFFFF, dark: 0x25293A, sheet: 0x343950)
    static let againInk = dynamic(0x101447, 0xF7F7FC)
    /// Secondary text.
    static let againMuted = dynamic(0x515778, 0xC3C7DB)
    /// Blue text and icons you press. In the dark it is too light to put white on: buttons use `againFill`.
    static let againAccent = dynamic(0x2037DE, 0xB9C4FF)
    /// Text and ticks on `againAccent` and `againFillMark`.
    static let againOnAccent = dynamic(0xFFFFFF, 0x1D2142)
    /// Blue under white text: the primary button.
    static let againFill = dynamic(0x2037DE, 0x4C63F2)
    /// Text on `againFill` and `againDestructive`.
    static let againOnKnob = Color.white
    /// Blue that marks something by itself: the selected segment or day, the tick of a logged set.
    static let againFillMark = dynamic(0x2037DE, 0xB9C4FF)
    /// Lavender: icon discs, the rest bar, statistics, secondary buttons.
    static let againSoft = surface(0xEEEEFF, dark: 0x343950, sheet: 0x444A66)
    /// Sheets.
    static let againSheet = againBackground
    /// Row separators.
    static let againHairline = dynamic(0xE4E5F2, 0x454B66)
    /// Field borders.
    static let againFieldBorder = dynamic(0xE4E5F2, 0x959DC4)
    static let againTickMinor = dynamic(0xC9CBE0, 0x8389AC)
    static let againTickMajor = dynamic(0x8387A6, 0xB4BAD6)
    /// Apricot: the current set and the PM badge, with its text, border and empty ring.
    static let againPeach = dynamic(0xFFEBDE, 0xFFCBA6)
    static let againPeachInk = dynamic(0x8C421F, 0x2A1A10)
    static let againPeachBorder = dynamic(0xAB4A16, 0xFFCBA6)
    static let againPeachRing = dynamic(0xAB4A16, 0x6B4029)
    /// Ink and secondary text where they sit on apricot: dark in both appearances.
    static let againOnPeach = dynamic(0x101447, 0x2A1A10)
    static let againPeachMuted = dynamic(0x515778, 0x6B4029)
    /// The "PR" tag on the apricot row: in the dark its two colours swap, to stand out.
    static let againRowTag = dynamic(0xFFEBDE, 0x2A1A10)
    static let againRowTagInk = dynamic(0x8C421F, 0xFFCBA6)
    /// The empty ring of a set still to do.
    static let againTodoRing = againMuted
    static let againError = dynamic(0xB52636, 0xFFA8AE)
    static let againDestructive = dynamic(0xB52636, 0xD9364C)
    static let againDisabled = dynamic(0x515778, 0x9DA3C4)
    /// Plates and their numbers, heaviest first. The last four are pale and get an edge.
    static let againPlates: [(fill: Color, text: Color)] = [
        (dynamic(0x2037DE, 0xB9C4FF), dynamic(0xFFFFFF, 0x1D2142)),
        (dynamic(0x5667EA, 0x8B9BFA), dynamic(0xFFFFFF, 0x161A38)),
        (dynamic(0x101447, 0xF7F7FC), dynamic(0xFFFFFF, 0x1D2142)),
        (dynamic(0x6B73A6, 0x8389AC), dynamic(0xFFFFFF, 0x111327)),
        (dynamic(0xB9C0EE, 0xC9CDE6), dynamic(0x101447, 0x1D2142)),
        (dynamic(0xFFBF94, 0xFFCBA6), dynamic(0x3A1C08, 0x2A1A10)),
        (dynamic(0xFFDCC4, 0xE7A57C), dynamic(0x3A1C08, 0x2A1A10)),
        (dynamic(0xFFF0E6, 0xC98D6C), dynamic(0x3A1C08, 0x1C0F08)),
    ]
    /// The heavy plates and the drawings, one colour.
    static let againPlateOne = (fill: dynamic(0x2B2F55, 0xCDD1E4), text: dynamic(0xFFFFFF, 0x1D2142))
    /// The set opened inside the list: its surface, buttons and 1 pt hairline.
    static let againSetPanel = dynamic(0xFFEBDE, 0x333851)
    static let againSetPanelButton = dynamic(0xFFFFFF, 0x454B6B)
    static let againSetPanelEdge = dynamic(0xC9CBE0, 0x6D7499)
    /// Plates at rest; `againPlates` while they are being changed.
    static let againPlateRest = (fill: dynamic(0xA9ACCB, 0x9DA3C4), text: dynamic(0x101447, 0x111327), edge: dynamic(0x73779A, 0x8B91B4))
    static let againPlateRest25 = dynamic(0xF4CDB0, 0xC9A08A)
    static let againPlateRest125 = dynamic(0xF8DFCE, 0xB79585)
    static let againPlateRestPale = (text: dynamic(0x3A1C08, 0x1C0F08), edge: dynamic(0x9A6A4A, 0xB98A70))
    static let againPlateEdge = (full: dynamic(0x1B1E3D, 0x959DC4), pale: dynamic(0x8A5A3C, 0xC08A68))
    static let againSteelEdge = dynamic(0x73779A, 0x959DC4)
    /// The edge of the set panel's number boxes and quiet buttons.
    static let againEdge = dynamic(0xC9CBE0, 0x959DC4)
    /// The steel of a bar, top to bottom.
    static let againSteel = [dynamic(0xC3C6D6, 0x9298B5), dynamic(0xEEF0F7, 0xD4D8EA), dynamic(0x7D819B, 0x646A8A)]
    /// Behind the figures, in the dark only.
    static let againFigurePanel = dynamic(.clear, UIColor(hex: 0xECEDFF))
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
