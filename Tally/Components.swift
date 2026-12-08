import SwiftUI
import UIKit

// Shared pieces of the Dial look: titles, caps labels, wells, raised capsules, one CTA.

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.display(40, .bold))
            .tracking(-1.2)
            .foregroundStyle(Color.tallyInk)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(Color.tallyHairline).frame(height: 1)
    }
}

/// Small uppercase label that opens a section (12/600, +8 % tracking).
struct SectionLabel: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.text(12, .semibold))
                .tracking(1)
            Spacer()
            if let trailing {
                Text(trailing).font(.text(13, .medium)).monospacedDigit()
            }
        }
        .foregroundStyle(Color.tallyMuted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Small raised capsule (chips, secondary buttons). Selected = knob with ink text.
struct PillLabel: View {
    let text: String
    var selected: Bool
    var height: CGFloat = 38

    var body: some View {
        Text(text)
            .font(.text(14, .semibold))
            .lineLimit(1)
            .foregroundStyle(selected ? Color.tallyInk : Color.tallyMuted)
            .padding(.horizontal, 16)
            .frame(height: height)
            .raised(Capsule())
            .contentShape(Capsule())
    }
}

/// The 62 pt capsule call to action. `.accent` is the primary CTA; `.ink` a raised secondary.
struct BigButton: View {
    enum Fill { case accent, ink }
    let title: String
    var fill: Fill = .accent
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.display(20, .bold))
                .foregroundStyle(fill == .accent ? AnyShapeStyle(Ember.text) : AnyShapeStyle(Color.tallyInk))
                .shadow(color: fill == .accent ? Color(UIColor(hex: 0xFFB04A, alpha: 0.55)) : .clear, radius: 2.5)
                .shadow(color: fill == .accent ? Color(UIColor(hex: 0xFF3A14, alpha: 0.75)) : .clear, radius: 11, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .modifier(PlainGlassIf(on: fill != .accent))
                .contentShape(Capsule())
        }
        .buttonStyle(RowPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

/// Muted text button used under the main action.
struct QuietButton: View {
    let title: String
    var color: Color = .tallyMuted
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.text(15, .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Big number over a muted label.
struct StatBlock: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.display(30).monospacedDigit())
                .tracking(-0.8)
                .foregroundStyle(Color.tallyInk)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label)
                .font(.text(13))
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Segmented control: a well, the chosen option is a knob.
struct CapsuleSegments<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var height: CGFloat = 34

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, label in
                let on = value == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = value }
                } label: {
                    Text(label)
                        .font(.text(14, on ? .semibold : .medium).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.tallyOnKnob : Color.tallyMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .background { if on { Color.clear.knob(Capsule()) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .well(Capsule())
    }
}

/// Raised capsule button with an optional SF Symbol.
struct RaisedButton: View {
    let title: String
    var symbol: String? = nil
    var height: CGFloat = 34
    var color: Color = .tallyInk
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
                Text(title).font(.text(14, .semibold)).lineLimit(1)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 16)
            .frame(height: height)
            .raised(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// Accent-red back link for pushed screens (the system bar is hidden).
struct BackLink: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.tallyInk)
                .frame(width: 44, height: 44)
                .raised(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to \(title)")
    }
}

/// Keeps the swipe-back gesture working while the navigation bar is hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}


private struct PlainGlassIf: ViewModifier {
    let on: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if on { content.glass(Capsule()) } else { content.primaryGlass() }
    }
}
