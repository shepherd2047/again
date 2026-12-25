import SwiftUI
import UIKit

// Shared pieces: titles, buttons, segments, the back link.

struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.display(34, .bold))
            .tracking(-1)
            .foregroundStyle(Color.againInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(Color.againHairline).frame(height: 1)
    }
}

/// Title that opens a section.
struct SectionLabel: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text)
                .font(.display(21, .bold))
                .tracking(-0.5)
                .foregroundStyle(Color.againInk)
            Spacer()
            if let trailing {
                Text(trailing).font(.text(13, .medium)).monospacedDigit()
            }
        }
        .foregroundStyle(Color.againMuted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The full-width capsule button. `.accent` is the primary one, blue; `.ink` a lavender secondary.
struct BigButton: View {
    enum Fill { case accent, ink, destructive }
    let title: String
    var fill: Fill = .accent
    var enabled = true
    let action: () -> Void
    /// Corners stay 28 when large text makes the button taller.
    private static let shape = RoundedRectangle(cornerRadius: 28)

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.display(17, .bold))
                .foregroundStyle(!enabled ? Color.againDisabled : fill == .accent ? Dial.ctaLabel : fill == .destructive ? .white : Color.againAccent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background {
                    switch enabled ? fill : .ink {
                    case .accent: Self.shape.fill(Color.againFill)
                    case .destructive: Self.shape.fill(Color.againDestructive)
                    case .ink: Self.shape.fill(Color.againSoft)
                    }
                }
                .contentShape(Self.shape)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }
}

/// The look of the primary `BigButton`, for a control that is not a plain button (a share link).
struct BigButtonLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.display(17, .bold))
            .foregroundStyle(Dial.ctaLabel)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.againFill, in: RoundedRectangle(cornerRadius: 28))
            .contentShape(RoundedRectangle(cornerRadius: 28))
    }
}

/// A label over one text field in a 70 pt frame: accent while typing, red when it can't be saved.
struct NameField: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    var error: String?
    var focus: FocusState<Bool>.Binding
    @Environment(\.colorScheme) private var scheme

    /// Light keeps the system's placeholder colour.
    private var placeholder: Text {
        scheme == .dark ? Text(prompt).foregroundStyle(Color.againDisabled) : Text(prompt)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let on = focus.wrappedValue
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.text(14)).foregroundStyle(Color.againMuted).accessibilityHidden(true)
                TextField(label, text: $text, prompt: error == nil ? placeholder : Text("—").foregroundStyle(Color.againError), axis: .vertical)
                    .font(.strong(17))
                    .foregroundStyle(Color.againInk)
                    .lineLimit(1...(ScreenFit.isLarge ? 8 : 4))
                    .focused(focus)
                    .submitLabel(.done)
                    // A field that grows takes Return as text; here it means "done".
                    .onChange(of: text) { _, new in
                        guard new.contains("\n") else { return }
                        text = new.replacingOccurrences(of: "\n", with: "")
                        focus.wrappedValue = false
                    }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .overlay { shape.strokeBorder(error != nil ? Color.againError : on ? Color.againAccent : Color.againFieldBorder, lineWidth: on || error != nil ? 2 : 1) }
            .contentShape(shape)
            .onTapGesture { focus.wrappedValue = true }
            if let error { Text(error).font(.text(17)).foregroundStyle(Color.againError).frame(minHeight: 24).padding(.bottom, 8) }
        }
    }
}

/// Cancel, title and Done over rows to drag into order. Works on a copy: only Done hands it back.
struct OrderList<Item: Identifiable>: View {
    @State var items: [Item]
    let name: (Item) -> String
    var detail: ((Item) -> String)?
    let cancel: () -> Void
    let done: ([Item]) -> Void
    /// All rows together: more than the plain height where a name wraps.
    @State private var rows: CGFloat = 0

    var body: some View {
        let height: CGFloat = (detail == nil ? 60 : 69) * max(1, ScreenFit.shared.factor)
        VStack(spacing: 0) {
            SheetBar(title: "Order", cancel: cancel, done: "Done") { done(items) }
            List {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name(item)).font(.strong(17)).foregroundStyle(Color.againInk)
                        if let detail { Text(detail(item)).font(.text(14)).foregroundStyle(Color.againMuted) }
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: height)
                    // The same without dragging.
                    .accessibilityElement(children: .combine)
                    .accessibilityActions {
                        if item.id != items.first?.id { Button("Move up") { move(item, -1) } }
                        if item.id != items.last?.id { Button("Move down") { move(item, 1) } }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                .onMove { items.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { rows = $1 }
            .frame(height: min(max(CGFloat(items.count) * height + 2, rows), 552))
        }
    }

    private func move(_ item: Item, _ by: Int) {
        guard let i = items.firstIndex(where: { $0.id == item.id }), items.indices.contains(i + by) else { return }
        withAnimation { items.swapAt(i, i + by) }
        Speech.say("\(name(item)), \(i + by + 1) of \(items.count)")
    }
}

/// Cancel, a small title, and the button that keeps the change. Where the three don't fit side by
/// side (large text), the title goes under the buttons. Only for a `fittedSheet`, which draws it above
/// what scrolls: iOS scrolls to the field being typed in and would take the bar along.
struct SheetBar: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    /// Without it there is only the button on the right.
    let cancel: (() -> Void)?
    let done: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Color.clear.frame(height: 0)
            .accessibilityHidden(true)
            .preference(key: SheetBarKey.self, value: AnyView(bar.disabled(!isEnabled)))
    }

    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            ZStack {
                // Room for the wider button on both sides keeps the title in the middle.
                HStack(spacing: 8) {
                    side.hidden()
                    heading.lineLimit(1).frame(maxWidth: .infinity)
                    side.hidden()
                }
                buttons
            }
            VStack(alignment: .leading, spacing: 4) {
                buttons
                heading
            }
        }
        .frame(minHeight: 48)
    }

    private var heading: some View {
        Text(title).font(.bounded(17, .bold)).foregroundStyle(Color.againInk).accessibilityAddTraits(.isHeader)
    }

    private var side: some View {
        ZStack {
            if cancel != nil { Text("Cancel") }
            Text(done)
        }
        .font(.bounded(17))
        .lineLimit(1)
    }

    private var buttons: some View {
        HStack {
            if let cancel { SheetTextButton(title: "Cancel", font: .bounded(17), action: cancel) }
            Spacer()
            SheetTextButton(title: done, enabled: enabled, edge: .trailing, font: .bounded(17), action: action)
        }
    }
}

/// "Cancel", "Save", "Done": the plain blue buttons along the top of a sheet.
struct SheetTextButton: View {
    let title: String
    var enabled = true
    /// Which end of a target wider than its word the word sits at.
    var edge: Alignment = .center
    var font = Font.strong(17)
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundStyle(enabled ? Color.againAccent : Color.againDisabled)
                // One word never breaks in two; it gets smaller if it has to.
                .lineLimit(title.contains(" ") ? nil : 1)
                .minimumScaleFactor(title.contains(" ") ? 1 : 0.6)
                .frame(minWidth: 44, minHeight: 44, alignment: edge)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(!enabled)
    }
}

/// "PR", "+1": what got better, on apricot.
struct PeachTag: View {
    let text: String
    /// On the apricot row, where in the dark it swaps its two colours to stand out.
    var onRow = false
    var body: some View {
        Text(text)
            .font(.text(12, .bold).monospacedDigit())
            .foregroundStyle(onRow ? Color.againRowTagInk : .againPeachInk)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(onRow ? Color.againRowTag : .againPeach, in: Capsule())
    }
}

/// Muted text button used under the main action.
struct QuietButton: View {
    let title: String
    var color: Color = .againMuted
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.text(15, .semibold))
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Segmented control: a lavender capsule, the chosen option filled blue.
struct CapsuleSegments<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var height: CGFloat = 44

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, label in
                let on = value == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = value }
                } label: {
                    Text(label)
                        .font(.text(15, .semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.againOnAccent : Color.againMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .background { if on { Color.clear.knob(Capsule()) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .well(Capsule())
    }
}

/// Said by VoiceOver, once, over whatever it is reading.
@MainActor
enum Speech {
    static var say: (String) -> Void = { text in
        var a = AttributedString(text)
        a.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(a).post()
    }
}

/// With Reduce Motion nothing slides or grows: changes are there at once. Sheets need their own.
private struct CalmMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    func body(content: Content) -> some View {
        content.transaction {
            guard calm else { return }
            $0.animation = nil
            $0.disablesAnimations = true
        }
    }
}

extension EnvironmentValues {
    /// Counts the taps on this tab while it is already open.
    @Entry var tabTaps = 0
}

/// A tap on the tab that is open: back to the top, or first out of a pushed page.
private struct ScrollsToTop: ViewModifier {
    @Environment(\.tabTaps) private var taps
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var position = ScrollPosition()
    /// Closes a pushed page; false when there was none.
    let close: () -> Bool

    func body(content: Content) -> some View {
        content.scrollPosition($position).onChange(of: taps) {
            guard !close() else { return }
            withAnimation(calm ? nil : .snappy(duration: 0.3)) { position.scrollTo(edge: .top) }
        }
    }
}

extension View {
    func calmMotion() -> some View { modifier(CalmMotion()) }
    func scrollsToTop(close: @escaping () -> Bool = { false }) -> some View { modifier(ScrollsToTop(close: close)) }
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

private struct SheetBarKey: PreferenceKey {
    static var defaultValue: AnyView? { nil }
    static func reduce(value: inout AnyView?, nextValue: () -> AnyView?) { value = value ?? nextValue() }
}

/// A bottom sheet as tall as what is in it, with the app's margins and corners.
private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = 300
    /// The `SheetBar` with the room above it; 0 without one.
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        // Scrolls only when it is taller than the screen (large text, a small phone, the keyboard).
        ScrollView {
            content
                .padding(.horizontal, Page.margin)
                .padding(.top, barHeight > 0 ? 0 : 27)
                .padding(.bottom, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: barHeight) }
        .overlayPreferenceValue(SheetBarKey.self, alignment: .top) { bar in
            VStack(spacing: 0) {
                if let bar { bar.padding(.horizontal, Page.margin).padding(.top, 21) }
            }
            .frame(maxWidth: .infinity)
            .background(Color.againSheet)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            .accessibilitySortPriority(1)
        }
        .calmMotion()
        .presentationDetents([.height(height + barHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(Color.againSheet)
    }
}

extension View {
    func fittedSheet() -> some View { modifier(FittedSheet()) }
}

/// "Templates … + New": a section title with a button on the right, 55 pt. The button goes under
/// the title when they don't fit side by side (large text).
struct SectionBar: View {
    let title: String
    var button: String?
    var label: String?
    var action: () -> Void = {}

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                heading.padding(.bottom, 10)
                Spacer(minLength: 8)
                control
            }
            VStack(alignment: .leading, spacing: 0) {
                heading.minimumScaleFactor(0.6)
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 55)
    }

    private var heading: some View {
        Text(title)
            .font(.display(21, .bold))
            .tracking(-0.52)
            .foregroundStyle(Color.againInk)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 20)
    }

    @ViewBuilder
    private var control: some View {
        if let button {
            SheetTextButton(title: button, edge: .trailing, action: action).accessibilityLabel(label ?? button)
        }
    }
}

/// "Bench Press / Barbell · Chest      3 sets": 69 pt with a line under it. With large text the
/// value moves under the rest.
struct TwoSided: View {
    let title: String
    var detail = ""
    let value: String

    var body: some View {
        let large = ScreenFit.isLarge
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.strong(17)).foregroundStyle(Color.againInk).multilineTextAlignment(.leading)
                if !detail.isEmpty {
                    Text(detail).font(.text(14).monospacedDigit()).foregroundStyle(Color.againMuted).multilineTextAlignment(.leading)
                }
            }
            if !large { Spacer(minLength: 0) }
            Text(value).font(.strong(16).monospacedDigit()).foregroundStyle(Color.againAccent).fixedSize()
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 69, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// The heading of a small sheet.
struct SheetHeading: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.display(21, .bold))
                .tracking(-0.52)
                .foregroundStyle(Color.againInk)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail).font(.text(17)).lineSpacing(3).foregroundStyle(Color.againMuted)
            }
        }
    }
}

/// One choice in a menu sheet: 60 pt, a hairline under it, a chevron when it leads further.
struct SheetRow: View {
    let title: String
    var leads = false
    var checked = false
    var destructive = false
    /// Room above and below a title of several lines.
    var inset: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(.strong(17)).foregroundStyle(destructive ? Color.againError : Color.againInk)
                Spacer(minLength: 8)
                if leads || checked {
                    Image(systemName: checked ? "checkmark" : "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.againAccent)
                }
            }
            .padding(.vertical, inset)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}
