import SwiftUI
import UIKit

/// "Edit set": the whole set on one screen, with its own keypad. Cancel, or a swipe down on the header,
/// leaves the set as it was.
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
    /// "Remove…", offered when there is a set to remove. The caller asks before removing.
    let onRemove: (() -> Void)?
    let onSave: (SetDraft) -> Void

    @State private var panel: SetPanelState
    @State private var pause: Task<Void, Never>?
    @State private var toast: String?
    @State private var toastTime: Task<Void, Never>?
    @State private var impact = UIImpactFeedbackGenerator(style: .light)
    @State private var picked = UISelectionFeedbackGenerator()

    init(name: String, position: String, draft: SetDraft, kind: PanelKind, exerciseKey: String, field: FieldKind,
         lastSet: SetEntry? = nil, lastTime: SetEntry? = nil, finished: Bool = false,
         onRemove: (() -> Void)? = nil, onSave: @escaping (SetDraft) -> Void) {
        self.name = name
        self.position = position
        self.lastSet = lastSet
        self.lastTime = lastTime
        self.finished = finished
        self.exerciseKey = exerciseKey
        self.onRemove = onRemove
        self.onSave = onSave
        let bar = kind == .barbell ? BarChoice.weight(exerciseKey, draft.unit) : nil
        _panel = State(initialValue: SetPanelState(draft: draft, kind: kind, bar: bar, field: field))
    }

    private var big: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { g in
            if big {
                scrolled
            } else {
                // With a home indicator, Save may sit lower, and the panel gets that room.
                let low: CGFloat = g.safeAreaInsets.bottom > 20 ? PanelMetrics.low : 0
                fixed(PanelMetrics.fitting(height: g.size.height + low), width: g.size.width, low: low)
            }
        }
        .background(Color.againSheet)
        .presentationDetents([.large])
        .presentationCornerRadius(28)
        .presentationBackground(Color.againSheet)
        // A swipe on the keys must not drag the panel away: only the header closes it.
        .interactiveDismissDisabled(true)
        .onChange(of: panel.bar) { _, bar in BarChoice.store(bar, exerciseKey, panel.unit) }
        .onChange(of: panel.draft.problem?.message) { old, new in
            guard let new else { return }
            if old == nil { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            Speech.say(new)
        }
        .onDisappear { pause?.cancel(); toastTime?.cancel() }
    }

    // MARK: Layouts

    private func fixed(_ m: PanelMetrics, width: CGFloat, low: CGFloat) -> some View {
        VStack(spacing: m.gap) {
            header(above: m.top, below: m.under)
            tiles(m).frame(height: m.tiles)
            infoRow.frame(height: PanelMetrics.info)
            stage.frame(maxHeight: .infinity)
            Group {
                if panel.kind.hasPlates { plateRack(height: m.rack) } else { cellRack(height: m.cellRow, columns: 4) }
            }
            // The plate row may reach a little further out: eight cells need the width.
            .padding(.horizontal, panel.kind.hasPlates ? min(0, 6 - m.margin) : 0)
            strip(columns: nil, height: PanelMetrics.strip)
            if m.caption { caption.frame(height: 22) }
            keypad(m, width: width - 2 * m.margin)
            if let save = m.save { saveButton(height: save, label: panel.saveLabel) }
        }
        .padding(.horizontal, m.margin)
        .padding(.bottom, m.save == nil ? m.gap : 4 - low)
    }

    /// Accessibility text sizes: one column that scrolls, with Save held at the bottom.
    private var scrolled: some View {
        ScrollView {
            VStack(spacing: 12) {
                header(above: PanelMetrics.tall.top, below: 0)
                tiles(nil)
                infoRow
                stage.frame(height: 170)
                if panel.kind.hasPlates { plateGrid } else { cellRack(height: 76, columns: 2) }
                strip(columns: 3, height: 72)
                caption
                keypad(nil, width: 0)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            saveButton(height: 72, label: panel.saveLabel)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.againSheet)
        }
    }

    /// Text in the fixed zones grows only a little, or it would not fit them.
    private func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        let most = big ? (size > 24 ? 1.5 : 1.8) : 1.15
        return .system(size: min(ScreenFit.shared.factor, most) * size, weight: weight).monospacedDigit()
    }

    private func shape(_ radius: CGFloat = 14) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    // MARK: Header

    private func header(above: CGFloat, below: CGFloat) -> some View {
        let top = HStack(spacing: 4) {
            Button { dismiss() } label: {
                Text("Cancel").font(font(17, .regular)).foregroundStyle(Color.againAccent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 72, minHeight: 48, alignment: .leading).contentShape(Rectangle())
            }
            if !big { title.frame(maxWidth: .infinity) } else { Spacer() }
            Group {
                if let onRemove {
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
        return VStack(alignment: .leading, spacing: 4) {
            top.frame(minHeight: PanelMetrics.header)
            if big { title }
        }
        .padding(.top, above)
        .padding(.bottom, below)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { if $0.translation.height > 60 { dismiss() } })
    }

    private var title: some View {
        VStack(alignment: big ? .leading : .center, spacing: 1) {
            Text(name).font(font(17)).foregroundStyle(Color.againInk)
                .lineLimit(big ? nil : 1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            subtitle.font(font(13, .medium)).foregroundStyle(Color.againMuted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    /// The set's place, and the rest running behind the panel.
    @ViewBuilder
    private var subtitle: some View {
        if let rest = store?.rest, rest.isActive {
            TimelineView(.periodic(from: .now, by: 0.5)) { t in
                Text("\(position) · Rest \(Fmt.clock(rest.remaining(at: t.date)))")
            }
        } else {
            Text(position)
        }
    }

    // MARK: Tiles

    private func tiles(_ m: PanelMetrics?) -> some View {
        let fields = panel.fields
        let layout = m == nil ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(TileRow())
        return layout {
            ForEach(fields, id: \.self) { tile($0, m) }
        }
    }

    private func tile(_ k: FieldKind, _ m: PanelMetrics?) -> some View {
        let on = panel.selected == k, second = on && k != panel.fields.first
        let text = panel.text(k), shown = text.isEmpty ? "–" : localNumbers(text)
        let base = m?.value ?? 38
        let ink = second ? Color.againPeachInk : on ? Color.againOnKnob : Color.againInk
        let label = panel.label(k)
        return Button {
            picked.selectionChanged()
            panel.select(k)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                (Text(shown).font(font(shown.count > 5 ? 30 : base, .bold))
                    + Text(panel.unitName(k).isEmpty ? "" : " \(panel.unitName(k))").font(font(17)))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .layoutPriority(1)
                Text(localNumbers(label))
                    .font(font(base == 32 ? 13 : 15))
                    .lineLimit(m == nil ? nil : 2)
                    .minimumScaleFactor(11 / 15)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12)
            .padding(.vertical, m == nil ? 10 : 0)
            .frame(maxWidth: .infinity, maxHeight: m == nil ? nil : .infinity, alignment: .leading)
            .background(second ? Color.againPeach : on ? Color.againFill : Color.againSoft, in: shape(18))
            .overlay { if second { shape(18).strokeBorder(Color.againPeachBorder, lineWidth: 3) } }
            .contentShape(shape(18))
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(k == .weight ? "Weight" : panel.label(k).capitalized)
        .accessibilityValue(spoken(k))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint("Keypad types this")
        .accessibilityIdentifier("edit-\(k)")
    }

    private var unitWords: String { panel.unit == .kg ? "kilograms" : "pounds" }

    private func spoken(_ k: FieldKind) -> String {
        let text = panel.text(k)
        guard !text.isEmpty else { return "empty" }
        switch k {
        case .weight:
            let load = panel.kind == .barbell && panel.loaded && !panel.plates.isEmpty
                ? ", \(groupedList(panel.plates)) per side" : ""
            return "\(localNumbers(text)) \(unitWords)\(load)"
        case .reps: return text
        case .distance: return "\(localNumbers(text)) \(panel.unit == .kg ? "kilometres" : "miles")"
        case .seconds: return Duration.seconds(SetPanelState.seconds(text))
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        }
    }

    // MARK: Info row

    @ViewBuilder
    private var infoRow: some View {
        let layout = big ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            switch panel.info(note: finished) {
            case .problem(let message):
                message_(message)
            case .unloadable(let message, let near, let changeBar):
                message_(localNumbers(message))
                ForEach(near, id: \.self) { total in
                    Button {
                        picked.selectionChanged()
                        act { $0.pick(Fmt.number(total), in: .weight) }
                    } label: {
                        Text(localNumbers(Fmt.number(total))).font(font(17, .bold))
                            .foregroundStyle(Color.againOnKnob)
                            .frame(minWidth: 72, minHeight: 48).padding(.horizontal, 4)
                            .background(Color.againFill, in: shape())
                    }
                    .buttonStyle(PanelPressStyle())
                }
                if changeBar {
                    barMenu {
                        Text("Change bar").font(font(15, .bold)).foregroundStyle(Color.againOnKnob)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(minWidth: 72, minHeight: 48).padding(.horizontal, 8)
                            .background(Color.againFill, in: shape())
                    }
                }
            case .note:
                Text("Changes apply to this workout only.").font(font(15, .regular)).foregroundStyle(Color.againMuted)
                    .lineLimit(big ? nil : 2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            case .chips:
                if let lastSet { chip("Last set", lastSet) }
                if let lastTime { chip("Last time", lastTime) }
                if lastSet == nil && lastTime == nil { Color.clear.frame(height: 1) }
            }
        }
    }

    private func message_(_ text: String) -> some View {
        Text(text).font(font(15)).foregroundStyle(Color.againError)
            .lineLimit(big ? nil : 2).minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: big)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .accessibilityIdentifier("edit-note")
    }

    private func chip(_ title: String, _ set: SetEntry) -> some View {
        let value = localNumbers(SetPanelState.chipText(set, type: panel.draft.type, unit: panel.unit))
        return Button {
            picked.selectionChanged()
            act { $0.fill(from: set) }
            say(title)
        } label: {
            (Text("\(title)  ").font(font(15, .regular)).foregroundStyle(Color.againMuted)
                + Text(value).font(font(17, .bold)).foregroundStyle(Color.againInk))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: big ? 64 : 48)
                .overlay { shape().strokeBorder(Color.againHairline, lineWidth: 1.5) }
                .contentShape(shape())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityLabel("\(title), \(value)")
    }

    // MARK: Picture

    private var stage: some View {
        Group {
            if panel.kind == .barbell {
                GeometryReader { g in
                    let button: CGFloat = big ? 64 : 24
                    let room = max(0, g.size.height - button)
                    // Small plates leave air above and below the drawing: the bar button moves up
                    // into the lower part, so both sit in the middle together.
                    let air = max(0, BarbellPicture.air(around: panel.plates, panel.unit, height: room) - 6)
                    VStack(spacing: 0) {
                        BarbellPicture(plates: panel.plates, unit: panel.unit, faded: panel.unloadable && panel.settled) { i in
                            takeOff(at: i)
                        }
                        .frame(height: room)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(barLabel)
                        .accessibilityActions {
                            if let last = panel.plates.last {
                                Button("Take off \(Fmt.number(last)) \(unitWords)") { takeOff(at: nil) }
                            }
                        }
                        barMenu {
                            HStack(spacing: 4) {
                                Text("\(localNumbers(Fmt.number(panel.bar))) \(panel.unit.rawValue) bar")
                                Image(systemName: "chevron.down").imageScale(.small)
                            }
                            .font(font(14))
                            .foregroundStyle(Color.againAccent)
                            .frame(minWidth: 112, minHeight: button)
                            // 48 pt to touch, reaching up under the bar.
                            .padding(.top, 24)
                            .contentShape(Rectangle())
                            .padding(.top, -24)
                        }
                        .offset(y: -air)
                        .animation(calm ? nil : .easeOut(duration: 0.25), value: air)
                    }
                }
            } else {
                LoadPicture(kind: panel.kind, unit: panel.unit, text: panel.text(panel.cellField), plates: panel.drawn)
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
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

    private var barLabel: String {
        let on = panel.plates.isEmpty ? "no plates" : panel.plates.map { Fmt.number($0) }.joined(separator: ", ")
        let total = panel.weight.map { "Total \(Fmt.number($0)) \(unitWords)." } ?? ""
        return "\(Fmt.number(panel.bar)) \(panel.unit == .kg ? "kilogram" : "pound") bar. Each side: \(on). \(total)"
    }

    private func barMenu(@ViewBuilder label: () -> some View) -> some View {
        Menu {
            Picker("Bar weight", selection: Binding(get: { panel.bar }, set: { bar in
                act { $0.setBar(bar) }
                say("\(Fmt.number(bar)) \(panel.unit.rawValue) bar. Remembered for this exercise")
            })) {
                ForEach(BarbellLoad.bars(panel.unit), id: \.self) { b in
                    Text("\(localNumbers(Fmt.number(b))) \(panel.unit.rawValue)").tag(b)
                }
            }
        } label: { label() }
    }

    // MARK: Rack

    /// Heaviest first, all in one row.
    private func plateRack(height: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(BarbellLoad.plates(panel.unit).enumerated()), id: \.element.weight) { rank, p in
                plateCell(rank, p, height: height)
            }
        }
    }

    private var plateGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
            ForEach(Array(BarbellLoad.plates(panel.unit).enumerated()), id: \.element.weight) { rank, p in
                plateCell(rank, p, height: 92)
            }
        }
    }

    private func plateCell(_ rank: Int, _ p: PlateSpec, height: CGFloat) -> some View {
        let count = panel.drawn.filter { $0 == p.weight }.count
        let colors = Color.againPlates[rank]
        let disc = min(30 + 14 * p.diameter, height - 19)
        let name = localNumbers(Fmt.number(p.weight))
        return Button { add(p.weight) } label: {
            VStack(spacing: 0) {
                Text(name)
                    .font(.system(size: name.count > 3 ? 12 : name.count > 2 ? 14 : 16, weight: .heavy).monospacedDigit())
                    .foregroundStyle(colors.text)
                    .frame(width: disc, height: disc)
                    .background(colors.fill, in: Circle())
                    .overlay { if rank >= 4 { Circle().strokeBorder(Color.againMuted, lineWidth: 1) } }
                    .frame(maxHeight: .infinity)
                    .padding(.top, 3)
                Text(count > 0 ? "×\(count)" : " ")
                    .font(font(13, .heavy))
                    .foregroundStyle(Color.againMuted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.bottom, 1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Color.againSoft, in: shape(12))
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.number(p.weight)) \(panel.unit == .kg ? "kilogram" : "pound") plate")
        .accessibilityValue("\(count) \(panel.kind == .weighted ? "on the belt" : "on each side")")
        .accessibilityHint(panel.kind == .weighted ? "Adds one to the belt" : "Adds one to each side")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plate-\(Fmt.number(p.weight))")
    }

    private func cellRack(height: CGFloat, columns: Int) -> some View {
        let k = panel.cellField, cells = panel.cells
        return Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: cells.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(cells[start..<min(start + columns, cells.count)], id: \.self) { value in
                        let on = panel.isCurrent(value, in: k)
                        Button {
                            picked.selectionChanged()
                            act { $0.pick(value, in: k) }
                        } label: {
                            Text(localNumbers(value)).font(font(21, .bold))
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(on ? Color.againOnKnob : Color.againInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: height)
                                .background(on ? Color.againFill : Color.againSoft, in: shape())
                                .contentShape(shape())
                        }
                        .buttonStyle(PanelPressStyle())
                        .accessibilityLabel(k == .weight ? "\(value) \(unitWords)" : k == .reps ? "\(value) reps" : value)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("cell-\(value)")
                    }
                }
            }
        }
    }

    // MARK: Strip

    private func strip(columns: Int?, height: CGFloat) -> some View {
        let layout = columns.map { AnyLayout(GridRows(columns: $0, spacing: 6)) } ?? AnyLayout(HStackLayout(spacing: 6))
        return layout {
            if let reps = panel.stripReps {
                ForEach(reps, id: \.self) { value in
                    stripButton(value, on: panel.isCurrent(value, in: .reps), height: height, label: "\(value) reps") {
                        $0.pick(value, in: .reps)
                    }
                }
            } else {
                let k = panel.selected
                ForEach(panel.stripSteps, id: \.label) { s in
                    stripButton(localNumbers(s.label), on: false, height: height, label: s.label) { $0.step(k, by: s.delta) }
                }
            }
        }
    }

    private func stripButton(_ text: String, on: Bool, height: CGFloat, label: String,
                             _ action: @escaping (inout SetPanelState) -> Void) -> some View {
        Button {
            picked.selectionChanged()
            act(action)
        } label: {
            Text(text).font(font(19, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(on ? Color.againPeachInk : Color.againInk)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(on ? Color.againPeach : .clear, in: shape())
                .overlay { shape().strokeBorder(on ? Color.againPeachBorder : .againHairline, lineWidth: on ? 3 : 1.5) }
                .contentShape(shape())
        }
        .buttonStyle(PanelPressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("strip-\(label)")
    }

    // MARK: Keypad

    private var secondSelected: Bool { panel.selected != panel.fields.first }

    private var caption: some View {
        let what = switch panel.selected {
        case .weight: "weight (\(panel.unit.rawValue))"
        case .reps: "reps"
        case .seconds: "time"
        case .distance: "distance (\(panel.unit.distanceLabel))"
        }
        return Text("Keypad types \(what)").font(font(13, .bold))
            .foregroundStyle(secondSelected ? Color.againPeachBorder : Color.againAccent)
    }

    private static let keyRows: [[SetPanelState.Key]] = [
        [.digit(1), .digit(2), .digit(3)], [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)], [.point, .digit(0), .delete],
    ]

    /// Three columns of keys and a narrower one beside them; at the largest sizes, that one goes under.
    @ViewBuilder
    private func keypad(_ m: PanelMetrics?, width: CGFloat) -> some View {
        let height = m?.key ?? 76
        let keys = VStack(spacing: PanelMetrics.keyGap) {
            ForEach(Self.keyRows.indices, id: \.self) { row in
                HStack(spacing: PanelMetrics.keyGap) {
                    ForEach(Self.keyRows[row].indices, id: \.self) { key(Self.keyRows[row][$0], height: height) }
                }
            }
        }
        if let m {
            let column = max(48, (width - 3 * PanelMetrics.keyGap) * 0.9 / 3.9)
            HStack(alignment: .top, spacing: PanelMetrics.keyGap) {
                keys
                VStack(spacing: PanelMetrics.keyGap) { side(height: height, saveHere: m.save == nil) }
                    .frame(width: column)
            }
        } else {
            keys
            HStack(spacing: PanelMetrics.keyGap) { side(height: height, saveHere: false) }
        }
    }

    private func key(_ key: SetPanelState.Key, height: CGFloat) -> some View {
        let dead = key == .point && panel.selected == .reps
        let peach = secondSelected
        let text: String? = switch key {
        case .digit(let d): String(d)
        case .point: panel.selected == .seconds ? "00" : (Locale.current.decimalSeparator ?? ".")
        case .delete: nil
        }
        return Button {
            // No haptic and no animation: typing has to feel instant.
            panel.press(key)
            waitForTyping()
        } label: {
            Group {
                if let text { Text(text) } else { Image(systemName: "delete.left") }
            }
            .font(font(26))
            .foregroundStyle(peach ? Color.againPeachKeyInk : Color.againInk)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(peach ? Color.againPeachKey : Color.againSoft, in: shape())
            .contentShape(shape())
        }
        .buttonStyle(PanelPressStyle())
        .disabled(dead)
        .opacity(dead ? 0.32 : 1)
        .accessibilityLabel(key == .delete ? "Delete" : key == .point && panel.selected != .seconds ? "Decimal point" : text ?? "")
        .accessibilityIdentifier("key-\(text ?? "delete")")
    }

    @ViewBuilder
    private func side(height: CGFloat, saveHere: Bool) -> some View {
        sideKey("Undo", icon: "arrow.uturn.backward", height: height, enabled: panel.canUndo) {
            impact.impactOccurred()
            act { $0.undo() }
            say("Undone")
            announceTotal()
        }
        switch panel.kind {
        case .barbell, .weighted:
            let last = panel.drawn.last
            sideKey(last.map { "Take off\n\(localNumbers(Fmt.number($0)))" } ?? "Take off", height: height,
                    enabled: last != nil) { takeOff(at: nil) }
            let belt = panel.kind == .weighted
            sideKey(belt ? "No\nweight" : "Empty\nbar", height: height,
                    enabled: belt ? panel.text(.weight) != "0" : !(panel.loaded && panel.plates.isEmpty)) {
                impact.impactOccurred()
                act { $0.empty() }
                announceTotal()
            }
        case .reps, .duration, .distance:
            Color.clear.frame(height: height)
            Color.clear.frame(height: height)
        default:
            let step = panel.kind.step(panel.unit)
            let name = localNumbers(Fmt.number(step))
            sideKey("− \(name)", height: height, enabled: true) { picked.selectionChanged(); act { $0.step(.weight, by: -step) } }
            sideKey("+ \(name)", height: height, enabled: true) { picked.selectionChanged(); act { $0.step(.weight, by: step) } }
        }
        if saveHere {
            saveButton(height: height, label: "Save")
        } else if !big {
            Color.clear.frame(height: height)
        }
    }

    private func sideKey(_ title: String, icon: String? = nil, height: CGFloat, enabled: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                if let icon { Image(systemName: icon) }
                Text(title).multilineTextAlignment(.center)
            }
            .font(font(15, .bold))
            .lineLimit(2).minimumScaleFactor(0.7)
            .foregroundStyle(Color.againAccent)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.32)
        .accessibilityLabel(title.replacingOccurrences(of: "\n", with: " "))
    }

    // MARK: Save

    private func saveButton(height: CGFloat, label: String) -> some View {
        let ok = panel.draft.problem == nil
        return Button {
            onSave(panel.draft)
            dismiss()
        } label: {
            Text(localNumbers(label))
                .font(font(19, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(ok ? Color.againOnKnob : Color.againDisabled)
                .padding(.horizontal, 8)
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

/// Shows the press at once and nothing else.
private struct PanelPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
    }
}

/// The first tile 1.7, the second 1; a single one is full width.
private struct TileRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let weights: [CGFloat] = subviews.count > 1 ? [1.7, 1] : [1]
        let room = bounds.width - 8 * CGFloat(subviews.count - 1)
        var x = bounds.minX
        for (view, weight) in zip(subviews, weights) {
            let w = room * weight / weights.reduce(0, +)
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w + 8
        }
    }
}

/// Equal columns, as many rows as it takes.
private struct GridRows: Layout {
    let columns: Int
    let spacing: CGFloat

    private func height(_ subviews: Subviews, _ width: CGFloat) -> CGFloat {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let w = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let rows = CGFloat((subviews.count + columns - 1) / columns)
        return CGSize(width: width, height: rows * height(subviews, w) + spacing * max(0, rows - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = (bounds.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let h = height(subviews, w)
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(i % columns) * (w + spacing),
                                   y: bounds.minY + CGFloat(i / columns) * (h + spacing)),
                       proposal: ProposedViewSize(width: w, height: h))
        }
    }
}
