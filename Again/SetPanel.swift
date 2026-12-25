import SwiftUI
import UIKit

/// "Edit set" (design b-final). It opens on the set itself: a picture, big numbers with − and +, and Save.
/// Plates or common values, and the keypad, are pages of their own, left with Back or Done.
/// Cancel, or a swipe down on the header of the first page, leaves the set as it was.
struct EditSetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(Store.self) private var store: Store?

    let name: String
    /// "Set 2 of 3".
    let position: String
    /// The set done just above, and the same set last time: each fills every value.
    let lastSet: SetEntry?
    let lastTime: SetEntry?
    /// Editing a finished workout.
    let finished: Bool
    /// Where the bar chosen for this exercise is kept.
    let exerciseKey: String
    /// Named in place of a picture for the kinds without one.
    let equipment: Equipment?
    /// "Remove…", offered when there is a set to remove. The caller asks before removing.
    let onRemove: (() -> Void)?
    let onSave: (SetDraft) -> Void

    @State private var panel: SetPanelState
    @State private var pause: Task<Void, Never>?
    @State private var toast: String?
    @State private var toastTime: Task<Void, Never>?
    @State private var impact = UIImpactFeedbackGenerator(style: .light)
    @State private var picked = UISelectionFeedbackGenerator()
    @AccessibilityFocusState private var numberFocused: Bool
    #if DEBUG
    /// Demo and picture runs only: a fixed rest text, and no home indicator to measure.
    var demoRest: String?
    var demoIndicator: Bool?
    #endif

    init(name: String, position: String, draft: SetDraft, kind: PanelKind, equipment: Equipment? = nil,
         exerciseKey: String, lastSet: SetEntry? = nil, lastTime: SetEntry? = nil, finished: Bool = false,
         onRemove: (() -> Void)? = nil, prepare: ((inout SetPanelState) -> Void)? = nil,
         onSave: @escaping (SetDraft) -> Void) {
        self.name = name
        self.position = position
        self.lastSet = lastSet
        self.lastTime = lastTime
        self.finished = finished
        self.exerciseKey = exerciseKey
        self.equipment = equipment
        self.onRemove = onRemove
        self.onSave = onSave
        let bar = kind == .barbell ? BarChoice.weight(exerciseKey, draft.unit) : nil
        var state = SetPanelState(draft: draft, kind: kind, bar: bar)
        prepare?(&state)
        _panel = State(initialValue: state)
    }

    private var big: Bool { typeSize.isAccessibilitySize }
    private var onMain: Bool { panel.page == .main }

    var body: some View {
        GeometryReader { g in
            if big {
                scrolled
            } else {
                fixed(size: g.size, indicator: indicator(g))
            }
        }
        .background(Color.againSheet)
        .presentationDetents([.large])
        .presentationCornerRadius(28)
        .presentationBackground(Color.againSheet)
        // A swipe on the buttons must not drag the panel away: only the header closes it.
        .interactiveDismissDisabled(true)
        .accessibilityAction(.escape) { leave() }
        .onChange(of: panel.bar) { _, bar in BarChoice.store(bar, exerciseKey, panel.unit) }
        .onChange(of: panel.draft.problem?.message ?? panel.plateProblem?.message) { old, new in
            guard let new else { return }
            if old == nil { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            Speech.say(new)
        }
        .onChange(of: panel.page) { _, page in if page != .main { numberFocused = true } }
        .onDisappear { pause?.cancel(); toastTime?.cancel() }
    }

    private func indicator(_ g: GeometryProxy) -> Bool {
        #if DEBUG
        if let demoIndicator { return demoIndicator }
        #endif
        return g.safeAreaInsets.bottom > 20
    }

    /// Back and Done on the other pages; Cancel on the first.
    private func leave() {
        if onMain { dismiss() } else { act { $0.done() } }
    }

    // MARK: Layouts

    private func fixed(size: CGSize, indicator: Bool) -> some View {
        let m = PanelMetrics.fitting(height: size.height)
        let f = m.frames(width: size.width, height: size.height, indicator: indicator)
        // The picture stays put on every page, and only gives way where a short screen needs the room.
        var picture = f.picture
        if !onMain { picture.size.height = max(0, min(picture.height, f.box.minY - 6 - picture.minY)) }
        return ZStack(alignment: .topLeading) {
            header.placed(f.header)
            stage(main: onMain).placed(picture)
            switch panel.page {
            case .main:
                pill(height: m.pill).placed(f.pill.insetBy(dx: (f.pill.width - 160) / 2, dy: (m.pill - 48) / 2))
                mainRow(panel.fields[0], frame: f.weight, m)
                if panel.fields.count > 1 { mainRow(panel.fields[1], frame: f.reps, m, lower: true) }
                bottomRow(height: m.row).placed(f.row)
            case .pick:
                numberBox(panel.pictureField, digits: m.boxDigits).placed(f.box)
                hintSlot.placed(f.hint)
                pickGrid(m, width: f.grid.width).placed(f.grid)
                pickRow(height: m.row, width: f.row.width).placed(f.row)
            case .type:
                numberBox(panel.selected, digits: panel.eachSide ? m.sideDigits : m.boxDigits).placed(f.box)
                typingRow(height: m.switchHeight).placed(f.switcher)
                keypad(height: m.key).placed(f.keys)
            }
            saveButton(height: m.save).placed(f.save)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Accessibility text sizes: one column that scrolls, with Save held at the bottom.
    private var scrolled: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 12) {
                    switch panel.page {
                    case .main: largeMain
                    case .pick: largePick
                    case .type: largeTyping
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }
            // Each page starts at its top; the keypad at its keys.
            .id(panel.page)
            .onAppear { showKeys(proxy) }
            .onChange(of: panel.page) { showKeys(proxy) }
        }
        .safeAreaInset(edge: .bottom) {
            saveButton(height: 88)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.againSheet)
        }
    }

    private func showKeys(_ proxy: ScrollViewProxy) {
        guard panel.page == .type else { return }
        // Once the page has been laid out.
        Task { proxy.scrollTo("keys", anchor: .bottom) }
    }

    @ViewBuilder
    private var largeMain: some View {
        header
        title
        numberBox(panel.fields[0], digits: 80).frame(minHeight: 150)
        stepPair(panel.fields[0])
        if let p = panel.plateProblem, p.hasButtons { fixButtons(p, height: 84) }
        if panel.fields.count > 1 {
            numberBox(panel.fields[1], digits: 80).frame(minHeight: 150)
            stepPair(panel.fields[1])
        }
        pill(height: 84)
        stage(main: true).frame(height: 170)
        earlierRow(height: 84)
        moreMenu { quiet("More", height: 84) }
    }

    @ViewBuilder
    private var largePick: some View {
        header
        title
        stage(main: false).frame(height: 170)
        numberBox(panel.pictureField, digits: 80).frame(minHeight: 150)
        hintSlot.frame(minHeight: 84)
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        LazyVGrid(columns: columns, spacing: 8) {
            if panel.kind.hasPlates {
                ForEach(Array(BarbellLoad.plates(panel.unit).enumerated()), id: \.element.weight) { rank, p in
                    plateCell(rank, p, width: 150, height: 92)
                }
            } else {
                ForEach(panel.cells, id: \.self) { valueCell($0, height: 76) }
            }
        }
        LazyVGrid(columns: columns, spacing: 8) { pickButtons(height: 76) }
    }

    @ViewBuilder
    private var largeTyping: some View {
        header
        numberBox(panel.selected, digits: 80).frame(minHeight: 130)
        typingRow(height: 64)
        keypad(height: 64).id("keys")
    }

    /// Text in the fixed zones grows only a little, or it would not fit them.
    private func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: scaled(size), weight: weight).monospacedDigit()
    }

    private func scaled(_ size: CGFloat) -> CGFloat {
        let most = big ? (size > 24 ? 1.5 : 1.8) : 1.15
        return min(ScreenFit.shared.factor, most) * size
    }

    private func shape(_ radius: CGFloat = 18) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 4) {
            Button { leave() } label: {
                Text(onMain ? "Cancel" : "‹ Back").font(font(17, .regular)).foregroundStyle(Color.againAccent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 72, minHeight: 48, alignment: .leading).contentShape(Rectangle())
            }
            .keyboardShortcut(.cancelAction)
            if big { Spacer() } else { title.frame(maxWidth: .infinity) }
            Group {
                if let onRemove, onMain {
                    Button { dismiss(); onRemove() } label: {
                        Text("Remove…").font(font(15)).foregroundStyle(Color.againError)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(minWidth: 72, minHeight: 48, alignment: .trailing).contentShape(Rectangle())
                    }
                } else {
                    Color.clear.frame(width: 72, height: 1)
                }
            }
        }
        .buttonStyle(PanelPressStyle())
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { if onMain, $0.translation.height > 60 { dismiss() } })
    }

    private var title: some View {
        VStack(alignment: big ? .leading : .center, spacing: 1) {
            Text(name).font(font(17)).foregroundStyle(Color.againInk)
                .lineLimit(big ? nil : 1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            subtitle.font(font(13, .medium)).foregroundStyle(Color.againMuted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: big ? .leading : .center)
    }

    /// The set's place, and the rest running behind the panel.
    @ViewBuilder
    private var subtitle: some View {
        if let rest = store?.rest, rest.isActive {
            TimelineView(.periodic(from: .now, by: 0.5)) { t in
                Text("\(position) · Rest \(Fmt.clock(rest.remaining(at: t.date)))")
            }
        } else {
            #if DEBUG
            Text(demoRest.map { "\(position) · Rest \($0)" } ?? position)
            #else
            Text(position)
            #endif
        }
    }

    // MARK: Picture

    /// On the first page the whole picture opens what the button under it opens.
    private func stage(main: Bool) -> some View {
        Group {
            if main {
                Button { openPick() } label: { picture(takesOff: false).contentShape(Rectangle()) }
                    .buttonStyle(PanelPressStyle())
                    .accessibilityLabel(panel.kind == .barbell ? barLabel : panel.pickTitle)
                    .accessibilityHidden(panel.kind != .barbell)
            } else {
                picture(takesOff: panel.page == .pick && panel.kind.hasPlates)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(pictureLabel)
                    .accessibilityHidden(!panel.kind.hasPlates)
                    .accessibilityActions {
                        if panel.page == .pick, let last = panel.drawn.last {
                            Button("Take off \(Fmt.number(last)) \(unitWords)") { takeOff(at: nil) }
                        }
                    }
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).font(font(13, .bold)).foregroundStyle(Color.againPeachInk)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Color.againPeach, in: Capsule())
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func picture(takesOff: Bool) -> some View {
        let faded = panel.unloadable && panel.settled
        let off: ((Int) -> Void)? = takesOff ? { takeOff(at: $0) } : nil
        if panel.kind == .barbell {
            BarbellPicture(plates: panel.plates, unit: panel.unit, faded: faded, takeOff: off)
        } else {
            LoadPicture(kind: panel.kind, unit: panel.unit, text: panel.text(panel.pictureField), plates: panel.drawn,
                        faded: faded, equipment: equipment, takeOff: off)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var barLabel: String {
        let on = panel.plates.isEmpty ? "no plates" : panel.plates.map { Fmt.number($0) }.joined(separator: ", ")
        let total = panel.weight.map { "Total \(Fmt.number($0)) \(unitWords)." } ?? ""
        return "\(barWords). Each side: \(on). \(total)"
    }

    private var pictureLabel: String {
        if panel.kind == .barbell { return barLabel }
        let on = panel.drawn.isEmpty ? "no plates" : panel.drawn.map { Fmt.number($0) }.joined(separator: ", ")
        return "Belt: \(on)."
    }

    private var barWords: String { "\(Fmt.number(panel.bar)) \(panel.unit == .kg ? "kilogram" : "pound") bar" }
    private var unitWords: String { panel.unit == .kg ? "kilograms" : "pounds" }

    private func pill(height: CGFloat) -> some View {
        Button { openPick() } label: {
            Text("\(panel.pickTitle) ›").font(font(15, .bold)).foregroundStyle(Color.againInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: big ? .infinity : 160)
                .frame(height: height)
                .background(Color.againSoft, in: Capsule())
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityLabel(panel.pickTitle)
        .accessibilityIdentifier("edit-pick")
    }

    // MARK: Numbers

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

    private func fieldName(_ k: FieldKind) -> String {
        switch k {
        case .weight: "Weight"
        case .reps: "Reps"
        case .seconds: "Time"
        case .distance: "Distance"
        }
    }

    /// The value as VoiceOver says it: what is on each side, and always the bar.
    private func boxValue(_ k: FieldKind) -> String {
        var parts = [spoken(k)]
        if panel.eachSide {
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

    /// A big number in its box. A tap opens the keypad; there, it is what the keys type.
    private func numberBox(_ k: FieldKind, digits: CGFloat) -> some View {
        let typing = panel.page == .type
        let side = typing && panel.eachSide
        let text = side ? panel.sideText : panel.text(k)
        let shown = text.isEmpty ? "–" : localNumbers(text)
        let size = big ? min(digits, 80) : digits
        let fresh = typing && panel.replacing
        let problem = k == .weight ? panel.plateProblem : nil
        let under = problem.map(\.message) ?? (side
            ? (panel.weight == nil ? "no total yet" : "\(panel.text(.weight)) \(panel.unit.rawValue) total")
            : panel.caption(k))
        let box = VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(shown).font(.system(size: size, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Color.againInk)
                    .lineLimit(1).minimumScaleFactor(0.3)
                    .background(fresh ? Color.againSoft : .clear, in: shape(10))
                if typing && !fresh {
                    Rectangle().fill(Color.againAccent).frame(width: 3, height: size * 0.8)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                }
                if !panel.unitName(k).isEmpty {
                    Text(panel.unitName(k)).font(.system(size: max(15, size * 0.3), weight: .bold))
                        .foregroundStyle(Color.againInk).fixedSize().padding(.leading, 2)
                }
            }
            .frame(height: big ? nil : size * (side ? 1 : 1.08))
            if side {
                Text("each side").font(font(15)).foregroundStyle(Color.againInk)
                    .frame(height: big ? nil : 17)
            }
            Text(localNumbers(under)).font(font(15))
                .foregroundStyle(problem == nil ? Color.againMuted : Color.againError)
                .lineLimit(big ? nil : 2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                .frame(height: big || !side ? nil : 17)
                .accessibilityIdentifier("edit-note")
        }
        // A time in the narrow lower box stays clear of the keypad sign.
        .padding(.horizontal, !typing && k == .seconds && panel.fields.count > 1 ? 28 : 14)
        .padding(.vertical, big ? 14 : 0)
        .frame(maxWidth: .infinity, maxHeight: big ? nil : .infinity)
        .overlay { shape(22).strokeBorder(typing ? Color.againInk : .againEdge, lineWidth: typing ? 3 : 1.5) }
        .overlay(alignment: .topTrailing) {
            if !typing {
                Image(systemName: "keyboard").font(.system(size: 17)).foregroundStyle(Color.againMuted)
                    .opacity(0.75).padding(.top, 8).padding(.trailing, 10)
            }
        }
        .contentShape(shape(22))

        return Group {
            if typing {
                box.accessibilityElement(children: .ignore)
                    .accessibilityLabel(fieldName(k))
                    .accessibilityValue(boxValue(k))
            } else {
                Button { openTyping(k) } label: { box }
                    .buttonStyle(PanelPressStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(fieldName(k))
                    .accessibilityValue(boxValue(k))
                    .accessibilityHint("Opens keypad")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { openTyping(k) }
                    .accessibilityAdjustableAction { direction in
                        let by = panel.mainStep(k)
                        act { $0.step(k, by: direction == .increment ? by : -by) }
                    }
            }
        }
        .accessibilityFocused($numberFocused)
        .accessibilityIdentifier("edit-\(k)")
    }

    private func stepTitle(_ k: FieldKind, _ sign: String) -> String {
        sign + (k == .seconds ? "15s" : localNumbers(Fmt.number(panel.mainStep(k))))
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

    /// − or +, which repeats while held.
    private func stepButton<S: Shape>(_ k: FieldKind, up: Bool, font size: CGFloat, in shape: S) -> some View {
        let delta = up ? panel.mainStep(k) : -panel.mainStep(k)
        let off = !up && !panel.canDecrease(k)
        return RepeatButton { repeating in
            picked.selectionChanged()
            act { $0.step(k, by: delta, repeating: repeating) }
        } label: {
            Text(stepTitle(k, up ? "+" : "−")).font(font(size, .bold)).foregroundStyle(Color.againInk)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.againSoft, in: shape)
                .contentShape(shape)
        }
        .disabled(off)
        .opacity(off ? 0.32 : 1)
        .accessibilityLabel(stepWords(k, up))
        .accessibilityIdentifier("\(up ? "plus" : "minus")-\(k)")
    }

    /// −, the number, +. The upper row has wide buttons, the lower one round ones.
    @ViewBuilder
    private func mainRow(_ k: FieldKind, frame: CGRect, _ m: PanelMetrics, lower: Bool = false) -> some View {
        let width = lower ? min(m.circle, frame.height) : m.stepWidth
        let height = lower ? width : frame.height
        let y = frame.minY + (frame.height - height) / 2
        let left = CGRect(x: frame.minX, y: y, width: width, height: height)
        let right = CGRect(x: frame.maxX - width, y: y, width: width, height: height)
        let box = CGRect(x: left.maxX + 10, y: frame.minY, width: max(0, frame.width - 2 * width - 20), height: frame.height)
        let shape = lower ? AnyShape(Circle()) : AnyShape(self.shape(26))
        stepButton(k, up: false, font: m.stepFont, in: shape).placed(left)
        numberBox(k, digits: lower ? m.repsDigits : m.digits).placed(box)
        stepButton(k, up: true, font: m.stepFont, in: shape).placed(right)
    }

    private func stepPair(_ k: FieldKind) -> some View {
        HStack(spacing: 12) {
            stepButton(k, up: false, font: 28, in: shape(22))
            stepButton(k, up: true, font: 28, in: shape(22))
        }
        .frame(height: 84)
    }

    // MARK: The row above Save

    private func soft(_ title: String, height: CGFloat) -> some View {
        Text(title).font(font(17, .bold)).foregroundStyle(Color.againInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Color.againSoft, in: shape())
            .contentShape(shape())
    }

    private func quiet(_ title: String, height: CGFloat, size: CGFloat = 15) -> some View {
        Text(title).font(font(size)).foregroundStyle(Color.againInk)
            .multilineTextAlignment(.center)
            .lineLimit(2).minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay { shape().strokeBorder(Color.againEdge, lineWidth: 1.5) }
            .contentShape(shape())
    }

    private func bottomRow(height: CGFloat) -> some View {
        HStack(spacing: 10) {
            if let p = panel.plateProblem, p.hasButtons {
                fixButtons(p, height: height)
            } else {
                earlierRow(height: height).frame(maxWidth: .infinity)
            }
            moreMenu { quiet("More", height: height) }.frame(width: 96)
        }
    }

    @ViewBuilder
    private func earlierRow(height: CGFloat) -> some View {
        switch panel.bottomRow(finished: finished, lastSet: lastSet, lastTime: lastTime) {
        case .fix, .empty:
            Color.clear.frame(height: 1)
        case .note:
            Text("Changes apply to this workout only.").font(font(15, .regular)).foregroundStyle(Color.againMuted)
                .lineLimit(big ? nil : 2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        case .same(let which):
            Text("✓ Same as \(which)").font(font(15)).foregroundStyle(Color.againMuted)
                .lineLimit(big ? nil : 1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        case .use(let which, let set):
            let value = words(set)
            Button {
                picked.selectionChanged()
                act { $0.fill(from: set) }
                say("Used \(which)")
            } label: {
                quiet("Use \(which) \(value)", height: height)
            }
            .buttonStyle(PanelPressStyle())
            .accessibilityLabel("Use \(which), \(value)")
            .accessibilityIdentifier("edit-earlier")
        }
    }

    private func words(_ set: SetEntry) -> String {
        localNumbers(SetPanelState.chipText(set, type: panel.draft.type, unit: panel.unit))
    }

    private func fixButtons(_ p: SetPanelState.PlateProblem, height: CGFloat) -> some View {
        HStack(spacing: 8) {
            ForEach(p.near, id: \.self) { total in
                let number = localNumbers(Fmt.number(total))
                Button {
                    picked.selectionChanged()
                    act { $0.pick(Fmt.number(total), in: .weight) }
                } label: {
                    soft(p.changeBar ? "Use \(number)" : number, height: height)
                }
                .accessibilityLabel("Use \(number) \(unitWords)")
                .accessibilityIdentifier("fix-\(Fmt.number(total))")
            }
            if p.changeBar {
                Menu { barPicker } label: { soft("Change bar", height: height) }
            }
        }
        .buttonStyle(PanelPressStyle())
    }

    private var barPicker: some View {
        Picker("Bar weight: \(localNumbers(Fmt.number(panel.bar))) \(panel.unit.rawValue)",
               selection: Binding(get: { panel.bar }, set: { bar in
            act { $0.setBar(bar) }
            say("\(Fmt.number(bar)) \(panel.unit.rawValue) bar. Remembered for this exercise")
        })) {
            ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                Text("\(localNumbers(Fmt.number(b))) \(panel.unit.rawValue)").tag(b)
            }
        }
    }

    private func moreMenu(@ViewBuilder label: () -> some View) -> some View {
        Menu {
            if let lastSet {
                Button("Use last set: \(words(lastSet))") { act { $0.fill(from: lastSet) }; say("Used last set") }
            }
            if let lastTime {
                Button("Use last time: \(words(lastTime))") { act { $0.fill(from: lastTime) }; say("Used last time") }
            }
            Button("Undo last change") { undo() }.disabled(!panel.canUndo)
            if panel.kind.hasPlates {
                Button(panel.kind == .weighted ? "No weight" : "Empty bar") { empty() }.disabled(!panel.canEmpty)
            }
            if panel.kind == .barbell {
                barPicker.pickerStyle(.menu)
            }
        } label: { label() }
        .menuOrder(.fixed)
        .accessibilityIdentifier("edit-more")
    }

    // MARK: Plates and common values

    /// Under the number: what puts it right, the plates as text, or how to add one.
    private var hintSlot: some View {
        Group {
            if panel.kind.hasPlates {
                switch panel.hint {
                case .fix(let p):
                    fixButtons(p, height: big ? 84 : 48)
                case .text(let text):
                    Text(localNumbers(text)).font(font(15)).foregroundStyle(Color.againMuted)
                        .lineLimit(big ? nil : 2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                }
            } else if panel.fields.count > 1 && !panel.kind.hasWeight {
                segmented([("Distance", panel.selected == .distance), ("Time", panel.selected == .seconds)],
                          height: big ? 64 : 44) { i in act { $0.select(i == 0 ? .distance : .seconds) } }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: big ? nil : .infinity)
    }

    /// Two choices in one well; the one that is on has a heavy edge.
    private func segmented(_ parts: [(String, Bool)], height: CGFloat, choose: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(parts.indices, id: \.self) { i in
                let on = parts[i].1
                Button { picked.selectionChanged(); choose(i) } label: {
                    Text(parts[i].0).font(font(16)).foregroundStyle(on ? Color.againInk : .againMuted)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(on ? Color.againSheet : .clear, in: shape(14))
                        .overlay { if on { shape(14).strokeBorder(Color.againInk, lineWidth: 3) } }
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .buttonStyle(PanelPressStyle())
        .padding(2)
        .frame(height: height)
        .background(Color.againSoft, in: shape(16))
    }

    /// Four to a row, a short last row centred.
    private func pickGrid(_ m: PanelMetrics, width: CGFloat) -> some View {
        let wide = (width - 3 * m.cellGap) / 4
        let plates = Array(BarbellLoad.plates(panel.unit).enumerated())
        let values = panel.kind.hasPlates ? [] : panel.cells
        let count = panel.kind.hasPlates ? plates.count : values.count
        return VStack(spacing: m.cellGap) {
            ForEach(Array(stride(from: 0, to: count, by: 4)), id: \.self) { start in
                HStack(spacing: m.cellGap) {
                    ForEach(start..<min(start + 4, count), id: \.self) { i in
                        Group {
                            if panel.kind.hasPlates {
                                plateCell(i, plates[i].element, width: wide, height: m.cell)
                            } else {
                                valueCell(values[i], height: m.cell)
                            }
                        }
                        .frame(width: wide)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func plateCell(_ rank: Int, _ p: PlateSpec, width: CGFloat, height: CGFloat) -> some View {
        let count = panel.drawn.filter { $0 == p.weight }.count
        let colors = plateColors(rank)
        let disc = max(30, min(height - 14, width - 20, (44 + 28 * p.diameter).rounded()))
        let name = localNumbers(Fmt.number(p.weight))
        return Button { add(p.weight) } label: {
            Text(name)
                .font(.system(size: name.count > 3 ? 17 : 20, weight: .heavy).monospacedDigit())
                .foregroundStyle(colors.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: disc, height: disc)
                .background(colors.fill, in: Circle())
                .overlay { if rank >= 5 { Circle().strokeBorder(Color.againMuted, lineWidth: 1) } }
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .overlay(alignment: .bottomTrailing) {
                    if count > 0 {
                        Text("×\(count)").font(font(13, .heavy)).foregroundStyle(Color.againMuted)
                            .padding(.trailing, 5).padding(.bottom, 2)
                    }
                }
                .background(Color.againSoft, in: shape())
                .contentShape(shape())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.number(p.weight)) \(panel.unit == .kg ? "kilogram" : "pound") plate")
        .accessibilityValue("\(count) \(panel.kind == .weighted ? "on the belt" : "on each side")")
        .accessibilityHint(panel.kind == .weighted ? "Adds one to the belt" : "Adds one to each side")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plate-\(Fmt.number(p.weight))")
    }

    private func valueCell(_ value: String, height: CGFloat) -> some View {
        let k = panel.cellField, on = panel.isCurrent(value, in: k)
        return Button {
            picked.selectionChanged()
            act { $0.pick(value, in: k) }
        } label: {
            Text(localNumbers(value)).font(font(24, .heavy)).foregroundStyle(Color.againInk)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Color.againSoft, in: shape())
                .overlay { if on { shape().strokeBorder(Color.againInk, lineWidth: 3) } }
                .contentShape(shape())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityLabel(k == .weight ? "\(value) \(unitWords)" : k == .reps ? "\(value) reps" : value)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("cell-\(value)")
    }

    private func pickRow(height: CGFloat, width: CGFloat) -> some View {
        let one = (width - 24) / 4
        return HStack(spacing: 8) {
            if panel.kind.hasPlates {
                takeOffButton(height: height).frame(width: one)
                undoButton(height: height).frame(width: one)
            } else {
                undoButton(height: height).frame(width: 2 * one + 8)
            }
            moreMenu { quiet("More", height: height) }.frame(width: one)
            doneButton(height: height).frame(width: one)
        }
    }

    /// The same, two to a row, at the largest sizes.
    @ViewBuilder
    private func pickButtons(height: CGFloat) -> some View {
        if panel.kind.hasPlates { takeOffButton(height: height) }
        undoButton(height: height)
        moreMenu { quiet("More", height: height) }
        doneButton(height: height)
    }

    private func takeOffButton(height: CGFloat) -> some View {
        let last = panel.drawn.last
        return Button { takeOff(at: nil) } label: {
            quiet(last.map { "Take off\n\(localNumbers(Fmt.number($0)))" } ?? "Take off", height: height, size: 14)
        }
        .buttonStyle(PanelPressStyle())
        .disabled(last == nil)
        .opacity(last == nil ? 0.32 : 1)
        .accessibilityLabel(last.map { "Take off \(Fmt.number($0))" } ?? "Take off")
        .accessibilityIdentifier("edit-takeoff")
    }

    private func undoButton(height: CGFloat) -> some View {
        Button { undo() } label: { quiet("Undo", height: height) }
            .buttonStyle(PanelPressStyle())
            .disabled(!panel.canUndo)
            .opacity(panel.canUndo ? 1 : 0.32)
            .accessibilityIdentifier("edit-undo")
    }

    private func doneButton(height: CGFloat) -> some View {
        Button { act { $0.done() } } label: { soft("Done", height: height) }
            .buttonStyle(PanelPressStyle())
            .accessibilityIdentifier("edit-done")
    }

    // MARK: Keypad

    /// Above the keys: Total | Each side, the chips for reps, or − and +, with Done.
    @ViewBuilder
    private func typingRow(height: CGFloat) -> some View {
        if panel.selected == .reps, let chips = panel.stripReps {
            let layout = big ? AnyLayout(ChipRows()) : AnyLayout(HStackLayout(spacing: 4))
            layout {
                ForEach(chips, id: \.self) { value in
                    let on = panel.isCurrent(value, in: .reps)
                    Button {
                        picked.selectionChanged()
                        act { $0.pick(value, in: .reps); $0.done() }
                    } label: {
                        Text(value).font(font(22, .heavy)).foregroundStyle(Color.againInk)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity)
                            .frame(height: height)
                            .background(Color.againSoft, in: shape(14))
                            .overlay { if on { shape(14).strokeBorder(Color.againInk, lineWidth: 3) } }
                            .contentShape(shape(14))
                    }
                    .buttonStyle(PanelPressStyle())
                    .accessibilityLabel("\(value) reps")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("strip-\(value) reps")
                }
            }
        } else if panel.selected == .weight {
            HStack(spacing: 8) {
                if panel.kind == .barbell {
                    segmented([("Total", !panel.eachSide), ("Each side", panel.eachSide)], height: height) { i in
                        act { $0.setEachSide(i == 1) }
                    }
                } else {
                    Spacer(minLength: 0)
                }
                doneButton(height: height).frame(width: big ? 110 : 92)
            }
        } else {
            let k = panel.selected
            HStack(spacing: 4) {
                ForEach(panel.typingSteps, id: \.label) { s in
                    RepeatButton { repeating in
                        picked.selectionChanged()
                        act { $0.step(k, by: s.delta, repeating: repeating) }
                    } label: {
                        Text(localNumbers(s.label)).font(font(16, .bold)).foregroundStyle(Color.againInk)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity)
                            .frame(height: height)
                            .background(Color.againSoft, in: shape(14))
                            .contentShape(shape(14))
                    }
                    .accessibilityLabel(s.label)
                    .accessibilityIdentifier("strip-\(s.label)")
                }
                doneButton(height: height).frame(width: 88).padding(.leading, 4)
            }
        }
    }

    private static let keyRows: [[SetPanelState.Key]] = [
        [.digit(1), .digit(2), .digit(3)], [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)], [.point, .digit(0), .delete],
    ]

    private func keypad(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(Self.keyRows.indices, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(Self.keyRows[row].indices, id: \.self) { key(Self.keyRows[row][$0], height: height) }
                }
            }
        }
    }

    private func keyLabel(_ text: String, size: CGFloat, height: CGFloat) -> some View {
        Text(text).font(font(size, size < 24 ? .bold : .medium))
            .foregroundStyle(Color.againInk)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.againHairline).frame(height: 1.5) }
            .contentShape(Rectangle())
    }

    /// The fourth row's first key: a decimal point, "00" for a time, Done beside the reps chips,
    /// and nothing for reps alone.
    @ViewBuilder
    private func key(_ key: SetPanelState.Key, height: CGFloat) -> some View {
        if key == .point, panel.selected == .reps {
            if panel.stripReps != nil {
                Button { act { $0.done() } } label: { keyLabel("Done", size: 19, height: height) }
                    .buttonStyle(PanelPressStyle())
                    .accessibilityIdentifier("edit-done")
            } else {
                keyLabel(" ", size: 30, height: height).accessibilityHidden(true)
            }
        } else {
            let text: String? = switch key {
            case .digit(let d): String(d)
            case .point: panel.selected == .seconds ? "00" : (Locale.current.decimalSeparator ?? ".")
            case .delete: nil
            }
            Button {
                // No haptic and no animation: typing has to feel instant.
                panel.press(key)
                waitForTyping()
            } label: {
                if let text {
                    keyLabel(text, size: 30, height: height)
                } else {
                    keyLabel(" ", size: 30, height: height)
                        .overlay { Image(systemName: "delete.left").font(font(24)).foregroundStyle(Color.againInk) }
                }
            }
            .buttonStyle(PanelPressStyle())
            .accessibilityLabel(key == .delete ? "Delete" : key == .point && panel.selected != .seconds ? "Decimal point" : text ?? "")
            .accessibilityIdentifier("key-\(text ?? "delete")")
        }
    }

    // MARK: Save

    private func saveButton(height: CGFloat) -> some View {
        let problem = panel.draft.problem?.message
        let ok = problem == nil
        return Button {
            onSave(panel.draft)
            dismiss()
        } label: {
            Text(localNumbers(problem ?? panel.saveLabel))
                .font(font(ok ? 20 : 18, .bold)).lineLimit(big ? 2 : 1).minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .foregroundStyle(ok ? Color.againOnKnob : Color.againMuted)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(ok ? Color.againFill : Color.againSoft, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PanelPressStyle())
        .disabled(!ok)
        .accessibilityIdentifier("edit-save")
    }

    // MARK: Actions

    private func act(_ change: (inout SetPanelState) -> Void) {
        pause?.cancel()
        change(&panel)
    }

    private func openPick() {
        picked.selectionChanged()
        act { $0.openPick() }
    }

    private func openTyping(_ k: FieldKind) {
        picked.selectionChanged()
        act { $0.openTyping(k) }
    }

    /// A moment after the last key, what is wrong with the plates shows.
    private func waitForTyping() {
        pause?.cancel()
        pause = Task {
            try? await Task.sleep(for: .milliseconds(800))
            if !Task.isCancelled { panel.settle() }
        }
    }

    private func add(_ plate: Double) {
        impact.impactOccurred()
        var told = ""
        act { told = $0.add(plate) }
        say(told)
        Speech.say("Added \(Fmt.number(plate))\(panel.kind == .weighted ? "" : " each side"). \(panel.text(.weight)) \(unitWords).")
    }

    private func takeOff(at index: Int?) {
        var told: String?
        act { told = $0.takeOff(at: index) }
        guard let told else { return }
        impact.impactOccurred()
        say(told)
        announceTotal()
    }

    private func undo() {
        impact.impactOccurred()
        act { $0.undo() }
        say("Undone")
        announceTotal()
    }

    private func empty() {
        impact.impactOccurred()
        act { $0.empty() }
        announceTotal()
    }

    private func announceTotal() {
        guard !panel.text(.weight).isEmpty, panel.kind.hasWeight else { return }
        Speech.say("\(panel.text(.weight)) \(unitWords).")
    }

    /// A word over the picture for a moment.
    private func say(_ text: String) {
        toastTime?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { toast = localNumbers(text) }
        toastTime = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { toast = nil } }
        }
    }
}

private extension View {
    /// At this place in the panel.
    func placed(_ r: CGRect) -> some View {
        frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
    }
}

/// Shows the press at once and nothing else.
private struct PanelPressStyle: ButtonStyle {
    var pressed: (Bool) -> Void = { _ in }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
            .onChange(of: configuration.isPressed) { _, down in pressed(down) }
    }
}

/// A button that acts again while held: after 0.4 s, every 0.12 s. `repeating` is false for the first
/// of those steps, so that one Undo takes back the whole hold.
private struct RepeatButton<Label: View>: View {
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
        .buttonStyle(PanelPressStyle { down in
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
}

/// The reps chips three to a row, at the largest sizes.
private struct ChipRows: Layout {
    private func height(_ subviews: Subviews, _ width: CGFloat) -> CGFloat {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let rows = CGFloat((subviews.count + 2) / 3)
        return CGSize(width: width, height: rows * height(subviews, (width - 16) / 3) + 8 * max(0, rows - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = (bounds.width - 16) / 3, h = height(subviews, w)
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(i % 3) * (w + 8), y: bounds.minY + CGFloat(i / 3) * (h + 8)),
                       proposal: ProposedViewSize(width: w, height: h))
        }
    }
}
