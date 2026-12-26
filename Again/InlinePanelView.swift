import SwiftUI
import UIKit

// The set opened inside the workout list, one flat card: header, picture, the values side by side, "…" and
// Log, then one opened part: plates, keys, reps or "…". Every change applies at once.

/// What the panel shows beside the set itself.
struct PanelContext {
    enum Mode: Equatable {
        /// Set to do: the primary button logs it.
        case toDo(number: Int)
        /// A logged set opened to correct it; `back` is the set to return to.
        case correcting(number: Int, back: Int?)
        /// A set of a finished workout: "Done".
        case history
    }

    var mode: Mode
    var number: Int
    var count: Int
    var equipment: Equipment?
    var lastSet: SetEntry?
    var lastTime: SetEntry?
    var rpe: Double?
    /// Why Log is off.
    var problem: String?

    var logged: Bool { if case .correcting = mode { true } else { mode == .history } }
}

/// What the panel asks of its screen.
struct PanelActions {
    var press: (SetPanelState.Key) -> Void
    var act: (_ repeating: Bool, _ body: (inout SetPanelState) -> Void) -> Void
    var undo: () -> Void
    /// Log, "Back to set N" or Done.
    var primary: () -> Void
    var setRPE: (Double?) -> Void
    var notDone: (() -> Void)?
    var remove: () -> Void
}

/// The parts of the panel's state that are about the screen, not the set. Kept by the screen, so it
/// outlives the list's rows.
@Observable @MainActor
final class PanelUI {
    enum Extra: Equatable { case reps, more }

    var extra: Extra?
    var confirmRemove = false
    /// The panel has just moved under the finger; the second tap of a double tap goes nowhere.
    private(set) var settling = false
    @ObservationIgnored private var settled: Task<Void, Never>?

    func settle(for time: Duration = .milliseconds(600)) {
        settling = true
        settled?.cancel()
        settled = Task { @MainActor [weak self] in
            try? await Task.sleep(for: time)
            if !Task.isCancelled { self?.settling = false }
        }
    }

    @ObservationIgnored let scroller = PanelScroller()
    /// The set what is out belongs to.
    @ObservationIgnored private var shown: SetRef?

    /// A set was asked for, with the reps grid if its reps were tapped.
    func open(_ ref: SetRef, reps: Bool) {
        reset()
        shown = ref
        if reps { extra = .reps }
    }

    /// The panel is on `ref` now; what was out on another set closes.
    func follow(_ ref: SetRef?) {
        guard ref != shown else { return }
        shown = ref
        reset()
    }

    func reset() {
        extra = nil
        confirmRemove = false
    }
}

/// What is open under the Log button; one at a time.
enum PanelContent: Equatable {
    case none, plates, keys, reps, more

    init(page: SetPanelState.Page, extra: PanelUI.Extra?) {
        switch page {
        case .pick: self = .plates
        case .type: self = .keys
        case .main:
            switch extra {
            case .reps?: self = .reps
            case .more?: self = .more
            case nil: self = .none
            }
        }
    }
}

/// The words of the panel, apart from its drawing.
enum PanelText {
    /// The card's first line: nothing on the left of a set to do; a correction says so.
    static func caption(_ c: PanelContext) -> String {
        if case .correcting(let n, _) = c.mode { "Correcting set \(n)" } else { "" }
    }

    /// On the right: last time's values alone.
    static func trailing(_ c: PanelContext, type: LogType, unit: WeightUnit) -> String {
        if case .correcting = c.mode { return "Already logged" }
        guard let l = c.lastTime else { return "" }
        return localNumbers(SetPanelState.chipText(l, type: type, unit: unit))
    }

    /// The same said aloud, with where the set stands.
    static func spokenHeader(_ c: PanelContext, type: LogType, unit: WeightUnit) -> String {
        if case .correcting(let n, _) = c.mode { return "Correcting set \(n), already logged" }
        let last = trailing(c, type: type, unit: unit)
        return (["Set \(c.number) of \(c.count)", c.rpe.map { "RPE \(Fmt.number($0))" },
                 last.isEmpty ? nil : "last time \(last)"] as [String?]).compactMap { $0 }.joined(separator: ", ")
    }

    /// "Log", "Enter at least 1 rep", "Back to set 3", "Done".
    static func primary(_ c: PanelContext) -> String {
        switch c.mode {
        case .history: return "Done"
        case .correcting(_, let back): return back.map { "Back to set \($0)" } ?? "Done"
        case .toDo: return c.problem.map { localNumbers($0) } ?? "Log"
        }
    }

    /// What VoiceOver says for the button: with the values it logs.
    static func spokenPrimary(_ c: PanelContext, value: String) -> String {
        guard case .toDo = c.mode, c.problem == nil else { return primary(c) }
        return ["Log", localNumbers(value)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The big number of a value.
    static func value(_ k: FieldKind, text: String, kind: PanelKind) -> String {
        if k == .weight, kind == .weighted { return (Double(text) ?? 0) > 0 ? "+\(localNumbers(text))" : "BW" }
        return text.isEmpty ? "–" : localNumbers(text)
    }

    static func unit(_ k: FieldKind, kind: PanelKind, unit: WeightUnit) -> String {
        switch k {
        case .reps: "reps"
        case .seconds: "time"
        case .distance: unit.distanceLabel
        case .weight:
            switch kind {
            case .weighted: "\(unit.rawValue) added"
            case .assisted: "\(unit.rawValue) assist"
            case .dumbbell: "\(unit.rawValue) each"
            default: unit.rawValue
            }
        }
    }

    /// "+10 each side · 155" after the plates change.
    static func plateToast(from old: [Double], to new: [Double], total: String) -> String? {
        let d = new.reduce(0, +) - old.reduce(0, +)
        guard abs(d) > 0.001 else { return nil }
        return localNumbers("\(d > 0 ? "+" : "−")\(Fmt.number(abs(d))) each side · \(total)")
    }
}

struct InlineSetPanel: View {
    let set: InlineSet
    let context: PanelContext
    let actions: PanelActions
    let ui: PanelUI
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var calm

    @State private var toast: String?
    @State private var moment: Task<Void, Never>?
    @State private var pause: Task<Void, Never>?
    @State private var impact = UIImpactFeedbackGenerator(style: .light)
    @State private var picked = UISelectionFeedbackGenerator()
    @AccessibilityFocusState private var valueFocused: Bool
    /// The card's width inside its sides, for how the values fit.
    @State private var inner: CGFloat = 0

    private var panel: SetPanelState { self.set.panel }
    private var big: Bool { typeSize.isAccessibilitySize }
    private var content: PanelContent { PanelContent(page: panel.page, extra: ui.extra) }
    private var correcting: Bool { if case .correcting = context.mode { true } else { false } }
    /// The picture's height; 0: none, and no gap for it.
    private var pictureHeight: CGFloat {
        switch panel.kind {
        case .barbell: BarGeometry.height
        case .dumbbell, .weighted: 64
        default: 0
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(spacing: 0) {
            SetCardHeader(title: PanelText.caption(context),
                          end: PanelText.trailing(context, type: panel.draft.type, unit: panel.unit))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PanelText.spokenHeader(context, type: panel.draft.type, unit: panel.unit))
            if pictureHeight > 0 {
                picture.frame(height: pictureHeight)
                    // The bar runs the full width of the card.
                    .padding(.horizontal, panel.kind == .barbell ? -Self.side : 0)
                    .padding(.bottom, 6)
            }
            values
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { inner = $0 }
            Group {
                if big {
                    VStack(spacing: 6) {
                        logButton
                        moreButton.frame(maxWidth: .infinity)
                    }
                } else {
                    HStack(spacing: 4) { moreButton.frame(width: 52).padding(.leading, -8); logButton }
                }
            }
            .padding(.top, 14)
            if ui.confirmRemove {
                removeConfirm.padding(.top, 8)
            } else if content != .none {
                opened.padding(.top, 8)
            }
        }
        .padding(.horizontal, Self.side)
        .padding(.bottom, 16)
        .background {
            shape.fill(Color.againSetPanel)
                .overlay { if correcting { shape.strokeBorder(Color.againAccent, lineWidth: 2) } }
        }
        .background { ScrollProbe(scroller: ui.scroller) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            ui.scroller.frame = $0
            ui.scroller.frameOwner = set.ref.setID
            // Header, then the picture and its gap.
            ui.scroller.valueOffset = SetCardHeader.height(big: big) + (pictureHeight > 0 ? pictureHeight + 6 : 0)
        }
        .onChange(of: ui.confirmRemove ? PanelContent.more : content) { old, new in
            ui.scroller.calm = calm
            ui.scroller.content(from: old, to: new)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { close() }
        .onChange(of: panel.plates) { old, new in
            guard panel.kind == .barbell else { return }
            flash(PanelText.plateToast(from: old, to: new, total: panel.text(.weight)))
        }
        .onChange(of: panel.draft.text(panel.fields[0])) { if panel.kind == .barbell { flash(toast) } }
        .onChange(of: set.ref) {
            moment?.cancel()
            toast = nil
            valueFocused = true
        }
    }

    // MARK: Parts

    private static var side: CGFloat { 16 }

    @ViewBuilder
    private var picture: some View {
        let onPlates = content == .plates
        let problem = panel.plateProblem
        let fixing = problem.map { $0.hasButtons || panel.kind == .weighted } ?? false
        ZStack {
            if panel.kind == .barbell {
                BarbellPicture(plates: panel.plates, unit: panel.unit, faded: panel.unloadable && panel.settled,
                               takeOff: onPlates ? { takeOff($0) } : nil)
            } else {
                LoadPicture(kind: panel.kind, unit: panel.unit, text: panel.text(.weight), plates: panel.drawn,
                            faded: panel.unloadable && panel.settled,
                            takeOff: onPlates ? { takeOff($0) } : nil)
            }
        }
        .contentShape(Rectangle())
        // Under the plates' own targets: a tap anywhere else opens them.
        .onTapGesture { if panel.kind.hasPlates { openPlates() } else { openKeys(.weight) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pictureLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if panel.kind.hasPlates { openPlates() } else { openKeys(.weight) } }
        .accessibilityIdentifier("set-picture")
        // What is wrong takes the drawing's place, at the same height.
        .opacity(fixing ? 0 : 1)
        .accessibilityHidden(fixing)
        .overlay {
            if let problem, fixing { fix(problem).padding(.horizontal, panel.kind == .barbell ? Self.side : 0) }
        }
        .overlay(alignment: .top) {
            // Never over the reason plates can't be shown.
            if let toast, problem == nil {
                Text(toast).font(font(13, .bold)).foregroundStyle(Color.againSetPanel)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Color.againAccent, in: Capsule())
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var pictureLabel: String {
        let on = panel.drawn.isEmpty ? "no plates" : panel.drawn.map { Fmt.number($0) }.joined(separator: ", ")
        let total = panel.weight.map { "Total \(Fmt.number($0)) \(unitWords)." } ?? ""
        switch panel.kind {
        case .barbell: return "\(barWords). Each side: \(on). \(total) Show plates"
        case .weighted: return "Belt: \(on). Show plates"
        default: return "\(context.equipment?.rawValue ?? "Weight"). \(total)"
        }
    }

    private func fix(_ p: SetPanelState.PlateProblem) -> some View {
        VStack(spacing: 6) {
            Text(localNumbers(p.message)).font(font(14, .bold)).foregroundStyle(Color.againError)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            if p.hasButtons {
                HStack(spacing: 8) {
                    ForEach(p.near, id: \.self) { total in
                        Button { act { $0.pick(Fmt.number(total), in: .weight) } } label: {
                            fixChip(localNumbers(Fmt.number(total))).frame(width: 76)
                        }
                        .accessibilityLabel("Use \(Fmt.number(total)) \(unitWords)")
                        .accessibilityIdentifier("fix-\(Fmt.number(total))")
                    }
                    if p.changeBar {
                        Menu {
                            ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                                Button("\(Fmt.number(b)) \(panel.unit.rawValue)") { act { $0.setBar(b) } }
                            }
                        } label: { fixChip("Change bar").frame(width: 112) }
                    }
                }
                .buttonStyle(RowPressStyle())
            }
        }
    }

    private func fixChip(_ title: String) -> some View {
        Text(title).font(font(16, .bold)).foregroundStyle(Color.againInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.againBackground, in: Capsule())
            .contentShape(Capsule())
    }

    // MARK: Values

    private static var numberSize: CGFloat { 40 }

    private func numberText(_ k: FieldKind) -> String {
        content == .keys && panel.selected == k && panel.eachSide
            ? (panel.text(.weight).isEmpty ? "–" : localNumbers(panel.text(.weight)))
            : PanelText.value(k, text: panel.text(k), kind: panel.kind)
    }

    /// The card's inner width before it is laid out: the screen's, less the list's and the card's sides.
    private var cardGuess: CGFloat { ScreenFit.shared.width - (ScreenFit.shared.width <= 375 ? 24 : 32) - 2 * Self.side }

    /// Side by side, split by a hairline; one under the other where a number would get too small.
    @ViewBuilder
    private var values: some View {
        let fields = panel.fields
        let widths = big ? nil : CardFit.columns(numbers: fields.map { CardFit.width(numberText($0), size: scaled(Self.numberSize)) },
                                                 in: inner > 0 ? inner : cardGuess)
        if let widths {
            HStack(spacing: 0) {
                ForEach(Array(fields.enumerated()), id: \.element) { i, k in
                    if i > 0 { Rectangle().fill(Color.againCardLine).frame(width: 1, height: 56) }
                    valueColumn(k, first: i == 0).frame(width: widths[i])
                }
            }
            .padding(.horizontal, -CardFit.bleed)
        } else {
            VStack(spacing: 4) {
                ForEach(Array(fields.enumerated()), id: \.element) { i, k in
                    if i > 0 { Rectangle().fill(Color.againCardLine).frame(height: 1) }
                    valueColumn(k, first: i == 0)
                }
            }
        }
    }

    private func valueColumn(_ k: FieldKind, first: Bool) -> some View {
        HStack(spacing: 0) {
            stepButton(k, up: false)
            valueButton(k, first: first)
            stepButton(k, up: true)
        }
    }

    private func valueButton(_ k: FieldKind, first: Bool) -> some View {
        let typing = content == .keys && panel.selected == k
        let side = typing && panel.eachSide
        let focused = typing || (content == .plates && k == .weight) || (content == .reps && k == .reps)
        let unit = PanelText.unit(k, kind: panel.kind, unit: panel.unit)
            + (side ? " · \(panel.sideText.isEmpty ? "–" : localNumbers(panel.sideText)) each side" : "")
        return Button {
            if k == .reps { openReps() } else { openKeys(k) }
        } label: {
            VStack(spacing: 0) {
                Text(numberText(k))
                    .font(.system(size: scaled(Self.numberSize), weight: .heavy).monospacedDigit())
                    .tracking(-1.8)
                    .foregroundStyle(focused ? Color.againAccent : .againInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .overlay(alignment: .bottom) {
                        if focused { Capsule().fill(Color.againAccent).frame(height: 3) }
                    }
                Text(unit).font(font(14, .medium)).foregroundStyle(Color.againMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fieldName(k))
        .accessibilityValue(boxValue(k))
        .accessibilityHint(k == .reps ? "Picks reps" : "Opens keypad")
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            let by = panel.mainStep(k)
            act { $0.step(k, by: direction == .increment ? by : -by) }
        }
        .modifier(Focus(on: first, state: $valueFocused))
        .accessibilityIdentifier("set-\(k)")
    }

    private struct Focus: ViewModifier {
        let on: Bool
        let state: AccessibilityFocusState<Bool>.Binding

        func body(content: Content) -> some View {
            if on { content.accessibilityFocused(state) } else { content }
        }
    }

    private func stepButton(_ k: FieldKind, up: Bool) -> some View {
        let by = panel.mainStep(k)
        let off = !up && !panel.canDecrease(k)
        return HoldButton { repeating in
            picked.selectionChanged()
            act(repeating: repeating) { $0.step(k, by: up ? by : -by, repeating: repeating) }
        } label: {
            Text(up ? "+" : "−")
                .font(.system(size: scaled(30), weight: .light))
                .foregroundStyle(Color.againAccent)
                .frame(width: CardFit.step, height: 56)
                .contentShape(Rectangle())
        }
        .disabled(off)
        .opacity(off ? 0.32 : 1)
        .accessibilityLabel(stepWords(k, up))
        .accessibilityIdentifier("\(up ? "plus" : "minus")-\(k)")
    }

    // MARK: "…" and Log

    private var moreButton: some View {
        let open = content == .more
        return Button {
            picked.selectionChanged()
            if open { close() } else { closePage(); ui.confirmRemove = false; ui.extra = .more }
        } label: {
            Group {
                if open {
                    Image(systemName: "xmark").font(.system(size: 19, weight: .bold))
                } else {
                    Text("•••").font(.system(size: 19, weight: .heavy)).tracking(2)
                }
            }
            .foregroundStyle(Color.againAccent)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(open ? "Close" : "More")
        .accessibilityIdentifier("set-more")
    }

    private var logButton: some View {
        LogButton(title: PanelText.primary(context), spoken: PanelText.spokenPrimary(context, value: panel.valueText),
                  off: context.problem != nil && !correcting) {
            impact.impactOccurred()
            actions.primary()
        }
    }

    // MARK: Opened

    @ViewBuilder
    private var opened: some View {
        switch content {
        case .none: EmptyView()
        case .plates: plateGrid
        case .keys: keys
        case .reps: repsGrid
        case .more: more
        }
    }

    private func grid<Content: View>(_ columns: Int, spacing: CGFloat = 6, @ViewBuilder _ content: () -> Content) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: spacing, content: content)
    }

    private func button(_ title: String, height: CGFloat = 48, on: Bool = false, id: String? = nil,
                        color: Color = .againAccent, action: @escaping () -> Void) -> some View {
        Button { picked.selectionChanged(); action() } label: {
            chip(title, height: height, on: on, color: color)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id ?? title)
    }

    /// Plain text; the chosen one is solid.
    private func chip(_ title: String, height: CGFloat, on: Bool = false, color: Color = .againAccent) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Text(title).font(font(16, .bold)).foregroundStyle(on ? Color.againSetPanel : color)
            .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(on ? Color.againAccent : .clear, in: shape)
            .contentShape(shape)
    }

    private var plateGrid: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                button("Type a number", id: "set-type") { openKeys(.weight) }
                button("Done", id: "set-done") { close() }
            }
            grid(4) {
                ForEach(Array(BarbellLoad.plates(panel.unit).enumerated()), id: \.element.weight) { rank, p in
                    plateCell(rank, p.weight)
                }
                Button { takeOff(nil) } label: { chip("Take off", height: 58) }
                    .buttonStyle(RowPressStyle())
                    .disabled(panel.drawn.isEmpty)
                    .opacity(panel.drawn.isEmpty ? 0.32 : 1)
                    .accessibilityLabel(panel.drawn.last.map { "Take off \(Fmt.number($0))" } ?? "Take off")
                    .accessibilityIdentifier("set-takeoff")
            }
        }
    }

    private func plateCell(_ rank: Int, _ weight: Double) -> some View {
        let count = panel.drawn.filter { $0 == weight }.count
        let disc: CGFloat = [52, 50, 48, 46, 44, 40, 38][min(rank, 6)]
        let name = localNumbers(Fmt.number(weight))
        return Button { add(weight) } label: {
            Text(name)
                .font(.system(size: name.count > 3 ? 13 : 16, weight: .heavy).monospacedDigit())
                .foregroundStyle(Color.againSetPanel)
                .frame(width: disc, height: disc)
                .background(Color.againAccent, in: Circle())
                .frame(maxWidth: .infinity, minHeight: 58)
                .overlay(alignment: .bottomTrailing) {
                    if count > 0 {
                        Text("×\(count)").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.againInk)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.number(weight)) \(panel.unit == .kg ? "kilogram" : "pound") plate")
        .accessibilityValue("\(count) \(panel.kind == .weighted ? "on the belt" : "on each side")")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plate-\(Fmt.number(weight))")
    }

    private static let keyRows: [[SetPanelState.Key]] = [
        [.digit(1), .digit(2), .digit(3), .delete], [.digit(4), .digit(5), .digit(6), .point],
        [.digit(7), .digit(8), .digit(9), .digit(0)],
    ]

    private var keys: some View {
        let k = panel.selected
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                if k == .weight, panel.kind == .barbell {
                    button("Total", on: !panel.eachSide, id: "set-total") { act { $0.setEachSide(false) } }
                    button("Each side", on: panel.eachSide, id: "set-eachside") { act { $0.setEachSide(true) } }
                } else {
                    // Time, distance and reps alone have their big steps here.
                    ForEach(panel.typingSteps, id: \.label) { s in
                        button(localNumbers(s.label), id: "strip-\(s.label)") { act { $0.step(k, by: s.delta) } }
                    }
                    if panel.typingSteps.isEmpty { Color.clear.frame(height: 1) }
                }
                button("Done", id: "set-done") { close() }
            }
            if k == .weight, !panel.kind.hasPlates {
                grid(4) {
                    ForEach(panel.cells, id: \.self) { v in
                        button(localNumbers(v), on: panel.isCurrent(v, in: k), id: "cell-\(v)", color: .againInk) { act { $0.pick(v, in: k) } }
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(Self.keyRows.indices, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(Self.keyRows[row], id: \.self.name) { key($0) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func key(_ key: SetPanelState.Key) -> some View {
        let seconds = panel.selected == .seconds
        let text: String? = switch key {
        case .digit(let d): String(d)
        case .point: seconds ? "00" : panel.selected == .reps ? "" : (Locale.current.decimalSeparator ?? ".")
        case .delete: nil
        }
        Button {
            // No haptic and no animation: typing has to feel instant.
            actions.press(key)
            waitForTyping()
        } label: {
            Group {
                if let text { Text(text) } else { Image(systemName: "delete.left") }
            }
            .font(.system(size: scaled(24), weight: .semibold))
            .foregroundStyle(Color.againInk)
            .frame(maxWidth: .infinity)
            .frame(height: big ? 64 : 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(text == "")
        .accessibilityHidden(text == "")
        .accessibilityLabel(key == .delete ? "Delete" : key == .point && !seconds ? "Decimal point" : text ?? "")
        .accessibilityIdentifier("key-\(key.name)")
    }

    private var repsGrid: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                button("123", id: "set-type") { openKeys(.reps) }
                if panel.fields.count == 1 {
                    button("−5") { act { $0.step(.reps, by: -5) } }
                    button("+5") { act { $0.step(.reps, by: 5) } }
                }
                button("Done", id: "set-done") { close() }
            }
            grid(5) {
                ForEach(1...20, id: \.self) { n in
                    button("\(n)", on: panel.text(.reps) == "\(n)", id: "reps-\(n)", color: .againInk) {
                        act { $0.pick("\(n)", in: .reps) }
                        close()
                    }
                }
            }
        }
    }

    private var more: some View {
        VStack(spacing: 6) {
            Text("RPE").font(font(13)).foregroundStyle(Color.againMuted).frame(maxWidth: .infinity, alignment: .leading)
            grid(5) {
                ForEach(Array(stride(from: 6.0, through: 10, by: 0.5)), id: \.self) { v in
                    button(localNumbers(Fmt.number(v)), on: context.rpe == v, id: "rpe-\(Fmt.number(v))", color: .againInk) {
                        actions.setRPE(context.rpe == v ? nil : v)
                    }
                    .accessibilityLabel("RPE \(Fmt.number(v))")
                }
            }
            if panel.kind == .barbell {
                Text("Bar").font(font(13)).foregroundStyle(Color.againMuted).frame(maxWidth: .infinity, alignment: .leading)
                grid(4) {
                    ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                        button(localNumbers(Fmt.number(b)), on: panel.bar == b, id: "bar-\(Fmt.number(b))", color: .againInk) { act { $0.setBar(b) } }
                            .accessibilityLabel("\(Fmt.number(b)) \(panel.unit.rawValue) bar")
                    }
                }
            }
            grid(big ? 1 : 2) {
                if let l = context.lastSet { button("Use last set", id: "use-set") { act { $0.fill(from: l) } } }
                if let l = context.lastTime { button("Use last time", id: "use-time") { act { $0.fill(from: l) } } }
            }
            grid(big ? 1 : 2) {
                button("Undo last change", id: "set-undo") { actions.undo() }
                    .disabled(!set.canUndo)
                    .opacity(set.canUndo ? 1 : 0.32)
                if panel.kind.hasPlates {
                    button(panel.kind == .weighted ? "No weight" : "Empty bar", id: "set-empty") { act { $0.empty() } }
                        .disabled(!panel.canEmpty)
                        .opacity(panel.canEmpty ? 1 : 0.32)
                }
            }
            if let notDone = actions.notDone { button("Not done", id: "set-notdone") { ui.reset(); notDone() } }
            button("Remove set", id: "set-remove", color: .againError) {
                if context.logged { ui.extra = nil; ui.confirmRemove = true } else { actions.remove() }
            }
        }
    }

    private var removeConfirm: some View {
        VStack(spacing: 6) {
            Text("Remove this logged set?").font(font(16, .bold)).foregroundStyle(Color.againInk)
                .frame(maxWidth: .infinity, minHeight: 32)
            HStack(spacing: 6) {
                button("Keep set") { ui.confirmRemove = false }
                button("Remove", color: .againError) { ui.confirmRemove = false; actions.remove() }
            }
        }
    }

    // MARK: Actions

    private func act(repeating: Bool = false, _ body: (inout SetPanelState) -> Void) {
        pause?.cancel()
        actions.act(repeating, body)
    }

    private func closePage() {
        if panel.page != .main { act { $0.done() } }
    }

    private func close() {
        closePage()
        ui.reset()
    }

    private func openPlates() {
        guard content != .plates else { return }
        picked.selectionChanged()
        ui.reset()
        act { $0.openPick() }
    }

    private func openKeys(_ k: FieldKind) {
        picked.selectionChanged()
        ui.reset()
        act { $0.openTyping(k) }
    }

    private func openReps() {
        picked.selectionChanged()
        closePage()
        ui.confirmRemove = false
        ui.extra = .reps
    }

    private func add(_ plate: Double) {
        impact.impactOccurred()
        act { _ = $0.add(plate) }
        announceTotal()
    }

    private func takeOff(_ index: Int?) {
        impact.impactOccurred()
        act { _ = $0.takeOff(at: index) }
        announceTotal()
    }

    private func announceTotal() {
        // After the change has reached the screen.
        Task { Speech.say("\(panel.text(.weight)) \(unitWords).") }
    }

    /// A moment after the last key, what is wrong with the plates shows.
    private func waitForTyping() {
        pause?.cancel()
        pause = Task {
            try? await Task.sleep(for: .milliseconds(800))
            if !Task.isCancelled { actions.act(false) { $0.settle() } }
        }
    }

    /// A word over the bar after a change of weight.
    private func flash(_ text: String?) {
        moment?.cancel()
        toast = text
        moment = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { toast = nil }
        }
    }

    // MARK: Words and sizes

    /// Text inside the panel grows only a little, or it would not fit its row.
    private func scaled(_ size: CGFloat) -> CGFloat {
        let most: CGFloat = big ? (size > 24 ? 1.5 : 1.8) : 1.15
        return min(ScreenFit.shared.factor, most) * size
    }

    private func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: scaled(size), weight: weight).monospacedDigit()
    }

    private var barWords: String { "\(Fmt.number(panel.bar)) \(panel.unit == .kg ? "kilogram" : "pound") bar" }
    private var unitWords: String { panel.unit == .kg ? "kilograms" : "pounds" }

    private func fieldName(_ k: FieldKind) -> String {
        switch k {
        case .weight: "Weight"
        case .reps: "Reps"
        case .seconds: "Time"
        case .distance: "Distance"
        }
    }

    private func spoken(_ k: FieldKind) -> String {
        let text = panel.text(k)
        guard !text.isEmpty else { return "empty" }
        switch k {
        case .weight: return "\(localNumbers(text)) \(unitWords)"
        case .reps: return text
        case .distance: return "\(localNumbers(text)) \(panel.unit == .kg ? "kilometres" : "miles")"
        case .seconds: return Duration.seconds(SetPanelState.seconds(text))
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        }
    }

    /// The value as VoiceOver says it: what is on each side, and always the bar.
    private func boxValue(_ k: FieldKind) -> String {
        var parts = [spoken(k)]
        if content == .keys, panel.eachSide, k == .weight {
            parts = ["\(panel.sideText.isEmpty ? "empty" : localNumbers(panel.sideText)) each side", "total \(spoken(k))"]
        } else if k == .weight {
            if let p = panel.plateProblem {
                parts.append(localNumbers(p.message))
            } else if panel.kind == .barbell, panel.weight.map({ $0 >= panel.bar }) == true {
                parts.append(localNumbers(panel.caption(k).components(separatedBy: " · ")[0]))
            } else if panel.kind != .barbell {
                parts.append(panel.caption(k))
            }
        }
        if k == .weight, panel.kind == .barbell { parts.append(barWords) }
        return parts.joined(separator: ", ")
    }

    private func stepWords(_ k: FieldKind, _ up: Bool) -> String {
        let amount = Fmt.number(panel.mainStep(k))
        let what = switch k {
        case .weight: "\(localNumbers(amount)) \(unitWords)"
        case .reps: "1 rep"
        case .seconds: "15 seconds"
        case .distance: "\(localNumbers(amount)) \(panel.unit == .kg ? "kilometres" : "miles")"
        }
        return "\(up ? "Add" : "Subtract") \(what)"
    }
}

extension SetPanelState.Key {
    var name: String {
        switch self {
        case .digit(let d): String(d)
        case .point: "point"
        case .delete: "delete"
        }
    }
}

/// A button that acts again while held: after 0.4 s, every 0.12 s. `repeating` is false for the first
/// of those steps, so that one Undo takes back the whole hold.
struct HoldButton<Label: View>: View {
    let action: (_ repeating: Bool) -> Void
    @ViewBuilder let label: Label

    @State private var repeats = 0
    @State private var task: Task<Void, Never>?

    var body: some View {
        Button {
            // The release after a hold is not one more step.
            if repeats == 0 { action(false) }
            repeats = 0
        } label: { label }
        .buttonStyle(HoldStyle { down in
            task?.cancel()
            guard down else { return }
            repeats = 0
            task = Task {
                try? await Task.sleep(for: .milliseconds(400))
                while !Task.isCancelled {
                    action(repeats > 0)
                    repeats += 1
                    try? await Task.sleep(for: .milliseconds(120))
                }
            }
        })
        .onDisappear { task?.cancel() }
    }

    private struct HoldStyle: ButtonStyle {
        let pressed: (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
                .onChange(of: configuration.isPressed) { _, down in pressed(down) }
        }
    }
}

/// The card's first line, small and one height, so that Log keeps its place.
struct SetCardHeader: View {
    let title: String
    let end: String
    @Environment(\.dynamicTypeSize) private var typeSize

    static func height(big: Bool) -> CGFloat { big ? 72 : 38 }

    var body: some View {
        let big = typeSize.isAccessibilitySize
        let layout = big && !title.isEmpty ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text(title).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Text(end).lineLimit(1).minimumScaleFactor(0.6)
        }
        .font(.system(size: min(ScreenFit.shared.factor, big ? 1.8 : 1.15) * 15, weight: .medium).monospacedDigit())
        .foregroundStyle(Color.againMuted)
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height(big: big))
    }
}

/// The card's solid button, on its own so what it shows can change.
struct LogButton: View {
    let title: String
    let spoken: String
    let off: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: action) {
            Text(title)
                .font(.system(size: min(ScreenFit.shared.factor, 1.8) * 18.5, weight: .bold).monospacedDigit())
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .foregroundStyle(off ? Color.againMuted : Color.againOnKnob)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(off ? Color.againBackground : Color.againFill, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(RowPressStyle())
        .disabled(off)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("set-log")
    }
}

/// How the values share the card's width.
enum CardFit {
    static let step: CGFloat = 44, size: CGFloat = 40
    /// How far the − and + reach into the card's sides.
    static let bleed: CGFloat = 8
    /// Numbers are never drawn smaller than this side by side.
    static let least: CGFloat = 0.6

    static func width(_ number: String, size: CGFloat) -> CGFloat {
        let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .heavy)
        return (number as NSString).size(withAttributes: [.font: font, .kern: -1.8]).width.rounded(.up)
    }

    /// The width of each column, − and + included, in a card `inner` wide with numbers this wide at full
    /// size. Nil: they do not fit side by side.
    static func columns(numbers: [CGFloat], in inner: CGFloat) -> [CGFloat]? {
        let n = numbers.count
        guard inner > 0 else { return nil }
        let total = inner + 2 * bleed - CGFloat(n - 1)
        if n == 1 { return [total] }
        let room = total - CGFloat(n) * 2 * step
        let need = numbers.reduce(0, +)
        guard room >= need * least else { return nil }
        // The design's share, the first a little wider, while every number fits it at full size.
        if n == 2 {
            let share = [total * 1.32 / 2.32, total / 2.32]
            if zip(share, numbers).allSatisfy({ $0 - 2 * step >= $1 }) { return share }
        }
        let scale = min(1, room / max(need, 1))
        let spare = max(0, room - need * scale) / CGFloat(n)
        return numbers.map { 2 * step + $0 * scale + spare }
    }
}
