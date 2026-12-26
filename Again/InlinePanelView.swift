import SwiftUI
import UIKit

// The set opened inside the workout list (design A + barbell 2): picture, value, reps, "…" and Log,
// then one opened part: plates, keys, reps or "…". Every change applies at once.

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
    static func caption(_ c: PanelContext) -> String {
        switch c.mode {
        case .correcting(let n, _): "Correcting set \(n)"
        default: (["Set \(c.number) of \(c.count)", c.rpe.map { "RPE \(Fmt.number($0))" }] as [String?])
            .compactMap { $0 }.joined(separator: " · ")
        }
    }

    static func trailing(_ c: PanelContext, type: LogType, unit: WeightUnit) -> String {
        if case .correcting = c.mode { return "Already logged" }
        guard let l = c.lastTime else { return "" }
        return "Last time " + localNumbers(SetPanelState.chipText(l, type: type, unit: unit))
    }

    /// "Log 155 lb × 5", "Enter at least 1 rep", "Back to set 3", "Done".
    static func primary(_ c: PanelContext, value: String) -> String {
        switch c.mode {
        case .history: return "Done"
        case .correcting(_, let back): return back.map { "Back to set \($0)" } ?? "Done"
        case .toDo:
            if let p = c.problem { return localNumbers(p) }
            return ["Log", localNumbers(value)].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    /// The small line under Log: only while a rest runs, so nobody presses it to rest.
    static func whenDone(_ c: PanelContext, resting: Bool) -> String? {
        guard resting, c.problem == nil, case .toDo(let n) = c.mode else { return nil }
        return "set \(n), when done"
    }

    /// The big number in a value box.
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

    static func step(_ k: FieldKind, up: Bool, by amount: Double) -> String {
        (up ? "+" : "−") + (k == .seconds ? "15s" : localNumbers(Fmt.number(amount)))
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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm

    /// Strong plate colours for a moment after a change.
    @State private var bright = false
    @State private var toast: String?
    @State private var moment: Task<Void, Never>?
    @State private var pause: Task<Void, Never>?
    @State private var impact = UIImpactFeedbackGenerator(style: .light)
    @State private var picked = UISelectionFeedbackGenerator()
    @AccessibilityFocusState private var valueFocused: Bool

    private var panel: SetPanelState { self.set.panel }
    private var big: Bool { typeSize.isAccessibilitySize }
    private var content: PanelContent { PanelContent(page: panel.page, extra: ui.extra) }
    private var resting: Bool { if case .toDo = context.mode { store.rest.isActive } else { false } }
    private var liveRest: Bool { context.mode != .history && store.rest.isActive }
    private var correcting: Bool { if case .correcting = context.mode { true } else { false } }
    /// The picture's height; 0: none, and no gap for it.
    private var pictureHeight: CGFloat {
        switch panel.kind {
        case .barbell: BarGeometry.height
        case .dumbbell, .weighted: 44
        default: 0
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            caption
            if pictureHeight > 0 {
                picture.frame(height: pictureHeight).padding(.bottom, 6)
            }
            VStack(spacing: 8) {
                ForEach(Array(panel.fields.enumerated()), id: \.element) { i, k in valueRow(k, first: i == 0) }
                if big {
                    logButton
                    moreButton.frame(maxWidth: .infinity)
                } else {
                    HStack(spacing: 6) { moreButton.frame(width: 64); logButton }
                }
            }
            if ui.confirmRemove {
                removeConfirm.padding(.top, 6)
            } else if content != .none {
                opened.padding(.top, 6)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .background {
            shape.fill(correcting ? Color.againSoft : .againSetPanel)
                .overlay {
                    shape.strokeBorder(correcting ? Color.againAccent : .againPeachBorder,
                                       lineWidth: correcting ? 2 : scheme == .dark ? 1.5 : 1)
                }
        }
        .background { ScrollProbe(scroller: ui.scroller) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            ui.scroller.frame = $0
            ui.scroller.frameOwner = set.ref.setID
            // Caption, then the picture and its gap.
            ui.scroller.valueOffset = 30 + (pictureHeight > 0 ? pictureHeight + 6 : 0)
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
            bright = false
            toast = nil
            valueFocused = true
        }
    }

    // MARK: Parts

    private var caption: some View {
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(PanelText.caption(context))
            if !big { Spacer(minLength: 0) }
            Text(PanelText.trailing(context, type: panel.draft.type, unit: panel.unit))
        }
        .font(font(13))
        .foregroundStyle(scheme == .dark ? Color.againPeachBorder : Color.againMuted)
        .lineLimit(big ? nil : 1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
    }

    @ViewBuilder
    private var picture: some View {
        let onPlates = content == .plates
        let problem = panel.plateProblem
        ZStack {
            if panel.kind == .barbell {
                BarbellPicture(plates: panel.plates, unit: panel.unit, faded: panel.unloadable && panel.settled,
                               full: onPlates || bright, takeOff: onPlates ? { takeOff($0) } : nil)
                if content == .none, problem == nil {
                    VStack(spacing: 0) {
                        Text("Plates").font(.system(size: 11, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(Color.againMuted)
                    .offset(y: 27)
                    .allowsHitTesting(false)
                }
            } else {
                LoadPicture(kind: panel.kind, unit: panel.unit, text: panel.text(.weight), plates: panel.drawn,
                            faded: panel.unloadable && panel.settled, equipment: context.equipment,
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
        .overlay {
            if let problem, problem.hasButtons || panel.kind == .weighted { fix(problem) }
        }
        .overlay(alignment: .top) {
            // Never over the reason plates can't be shown.
            if let toast, problem == nil {
                Text(toast).font(font(13, .bold)).foregroundStyle(Color.againPeachInk)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Color.againPeach, in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.againPeachBorder, lineWidth: 1) }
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
            Text(localNumbers(p.message)).font(font(13, .bold)).foregroundStyle(Color.againError)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            if p.hasButtons {
                HStack(spacing: 6) {
                    ForEach(p.near, id: \.self) { total in
                        Button { act { $0.pick(Fmt.number(total), in: .weight) } } label: {
                            chip(localNumbers(Fmt.number(total)), height: 48).frame(width: 72)
                        }
                        .accessibilityLabel("Use \(Fmt.number(total)) \(unitWords)")
                        .accessibilityIdentifier("fix-\(Fmt.number(total))")
                    }
                    if p.changeBar {
                        Menu {
                            ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                                Button("\(Fmt.number(b)) \(panel.unit.rawValue)") { act { $0.setBar(b) } }
                            }
                        } label: { chip("Change bar", height: 48).frame(width: 104) }
                    }
                }
                .buttonStyle(RowPressStyle())
            }
        }
    }

    // MARK: Values

    private func valueRow(_ k: FieldKind, first: Bool) -> some View {
        Group {
            if big {
                VStack(spacing: 6) {
                    valueBox(k, first: first).frame(minHeight: 84)
                    HStack(spacing: 6) { stepButton(k, up: false); stepButton(k, up: true) }.frame(height: 84)
                }
            } else {
                HStack(spacing: 6) {
                    stepButton(k, up: false).frame(width: 52)
                    valueBox(k, first: first)
                    stepButton(k, up: true).frame(width: 52)
                }
                .frame(height: first ? 68 : 52)
            }
        }
    }

    private func valueBox(_ k: FieldKind, first: Bool) -> some View {
        let typing = content == .keys && panel.selected == k
        let side = typing && panel.eachSide
        let text = side ? panel.sideText : panel.text(k)
        let number = Text(side ? (panel.text(.weight).isEmpty ? "–" : localNumbers(panel.text(.weight)))
                          : PanelText.value(k, text: text, kind: panel.kind))
            .font(.system(size: scaled(first ? 40 : 28), weight: .heavy).monospacedDigit())
            .foregroundStyle(Color.againInk)
        let unit = PanelText.unit(k, kind: panel.kind, unit: panel.unit)
            + (side ? " · \(panel.sideText.isEmpty ? "–" : localNumbers(panel.sideText)) each side" : "")
        let under = Text(unit).font(font(first ? 12 : 14)).foregroundStyle(Color.againMuted)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let ring = typing || (content == .plates && k == .weight) || (content == .reps && k == .reps)
        return Button {
            if k == .reps { openReps() } else { openKeys(k) }
        } label: {
            Group {
                if first || big {
                    VStack(spacing: -2) { number; under }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { number; under }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(first ? Color.againSetPanelButton : .clear, in: shape)
            .overlay { shape.strokeBorder(ring ? Color.againFill : .againSetPanelEdge, lineWidth: ring ? 3 : 1) }
            .contentShape(shape)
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
            boxed(PanelText.step(k, up: up, by: by), size: 19)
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
            VStack(spacing: 2) {
                if open {
                    Image(systemName: "xmark").font(.system(size: 19, weight: .bold))
                    if liveRest { restClock }
                } else {
                    if liveRest { restClock }
                    Text("•••").font(.system(size: liveRest ? 13 : 19, weight: .heavy)).tracking(2)
                }
            }
            .foregroundStyle(Color.againInk)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(Color.againSetPanelButton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.againSetPanelEdge, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel(open ? "Close" : liveRest ? "Rest and more" : "More")
        .accessibilityIdentifier("set-more")
    }

    private var restClock: some View {
        let rest = store.rest
        return TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let left = Int(rest.remaining(at: ctx.date).rounded(.up))
            Text("\(rest.isPaused ? "Held" : "Rest") \(Fmt.clock(Double(left)))")
                .font(.system(size: scaled(12), weight: .bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
        }
    }

    private var logButton: some View {
        let off = context.problem != nil && !correcting
        let small = PanelText.whenDone(context, resting: resting)
        return Button {
            impact.impactOccurred()
            actions.primary()
        } label: {
            VStack(spacing: 0) {
                Text(PanelText.primary(context, value: panel.valueText))
                    .font(.system(size: scaled(19), weight: .bold).monospacedDigit())
                if let small { Text(small).font(font(13)) }
            }
            .lineLimit(big ? 2 : 1).minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
            .foregroundStyle(off ? Color.againMuted : Color.againOnKnob)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(off ? Color.againSoft : Color.againFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(RowPressStyle())
        .disabled(off)
        .accessibilityIdentifier("set-log")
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
                        color: Color = .againInk, action: @escaping () -> Void) -> some View {
        Button { picked.selectionChanged(); action() } label: {
            chip(title, height: height, on: on, color: color)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id ?? title)
    }

    private func chip(_ title: String, height: CGFloat, on: Bool = false, color: Color = .againInk) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Text(title).font(font(16, .bold)).foregroundStyle(color)
            .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.againSetPanelButton, in: shape)
            .overlay { if on { shape.strokeBorder(Color.againFill, lineWidth: 3) } }
            .contentShape(shape)
    }

    private func boxed(_ title: String, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Text(title).font(.system(size: scaled(size), weight: .bold).monospacedDigit())
            .foregroundStyle(Color.againInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.againSetPanelButton, in: shape)
            .overlay { shape.strokeBorder(Color.againSetPanelEdge, lineWidth: 1) }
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
        let colors = plateColors(rank)
        let disc: CGFloat = rank < 4 ? 50 : rank == 4 ? 46 : 42
        let name = localNumbers(Fmt.number(weight))
        return Button { add(weight) } label: {
            Text(name)
                .font(.system(size: name.count > 3 ? 14 : 17, weight: .heavy).monospacedDigit())
                .foregroundStyle(colors.text)
                .frame(width: disc, height: disc)
                .background(colors.fill, in: Circle())
                .overlay { if rank >= 5 { Circle().strokeBorder(Color.againPlateEdge.pale, lineWidth: 1) } }
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(Color.againSetPanelButton, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if count > 0 {
                        Text("×\(count)").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.againInk)
                            .padding(.trailing, 5).padding(.bottom, 2)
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
                        button(localNumbers(v), on: panel.isCurrent(v, in: k), id: "cell-\(v)") { act { $0.pick(v, in: k) } }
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
            .overlay(alignment: .bottom) { Rectangle().fill(Color.againSetPanelEdge.opacity(0.6)).frame(height: 1) }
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
                    button("\(n)", on: panel.text(.reps) == "\(n)", id: "reps-\(n)") {
                        act { $0.pick("\(n)", in: .reps) }
                        close()
                    }
                }
            }
        }
    }

    private var more: some View {
        VStack(spacing: 6) {
            if liveRest { restControls }
            Text("RPE").font(font(13)).foregroundStyle(Color.againMuted).frame(maxWidth: .infinity, alignment: .leading)
            grid(5) {
                ForEach(Array(stride(from: 6.0, through: 10, by: 0.5)), id: \.self) { v in
                    button(localNumbers(Fmt.number(v)), on: context.rpe == v, id: "rpe-\(Fmt.number(v))") {
                        actions.setRPE(context.rpe == v ? nil : v)
                    }
                    .accessibilityLabel("RPE \(Fmt.number(v))")
                }
            }
            if panel.kind == .barbell {
                Text("Bar").font(font(13)).foregroundStyle(Color.againMuted).frame(maxWidth: .infinity, alignment: .leading)
                grid(4) {
                    ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                        button(localNumbers(Fmt.number(b)), on: panel.bar == b, id: "bar-\(Fmt.number(b))") { act { $0.setBar(b) } }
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

    private var restControls: some View {
        let rest = store.rest
        return grid(big ? 2 : 5) {
            button("−15 s", id: "rest-less") { rest.adjust(by: -15) }
            button(rest.isPaused ? "Resume" : "Pause", id: "rest-pause") { rest.togglePause() }
            button("+15 s", id: "rest-more") { rest.adjust(by: 15) }
            button("Reset", id: "rest-reset") { rest.reset() }
            button("Skip", id: "rest-skip") { rest.skip(); close() }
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

    /// Strong colours and a word over the bar after a change of weight.
    private func flash(_ text: String?) {
        moment?.cancel()
        bright = true
        toast = text
        moment = Task {
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            bright = false
            try? await Task.sleep(for: .milliseconds(400))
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
        case .weight: "weight by \(localNumbers(amount)) \(unitWords)"
        case .reps: "reps by 1"
        case .seconds: "time by 15 seconds"
        case .distance: "distance by \(localNumbers(amount)) \(panel.unit == .kg ? "kilometres" : "miles")"
        }
        return "\(up ? "Increase" : "Decrease") \(what)"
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
