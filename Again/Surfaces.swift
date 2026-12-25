import SwiftUI

// The flat surfaces of the Everyday style. Views reach them through `.raised(_:)`, `.well(_:)`, `.knob(_:)`
// and `CTAFill` in Theme.swift.

enum Surface {
    /// Lavender, pressable.
    case raised
    /// Lavender, holds other controls or data.
    case well
    /// Blue, the selected option.
    case knob
    /// Blue, the primary button.
    case cta

    var fill: Color {
        switch self {
        case .raised, .well: .againSoft
        case .knob: .againFillMark
        case .cta: .againFill
        }
    }
}

extension View {
    /// A flat surface behind this view, in the given shape.
    func surface<S: InsettableShape>(_ surface: Surface, _ shape: S) -> some View {
        background { SurfaceView(surface: surface, shape: shape) }
    }
}

struct SurfaceView<S: InsettableShape>: View {
    let surface: Surface
    let shape: S

    var body: some View {
        shape.fill(surface.fill)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Buttons dim while held.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
