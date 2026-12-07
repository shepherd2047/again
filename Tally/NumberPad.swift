import SwiftUI

/// Custom number pad docked at the bottom while a weight or reps field is active.
struct NumberPad: View {
    @Environment(Store.self) private var store
    private static let rpeValues: [Double] = Array(stride(from: 6.0, through: 10.0, by: 0.5))

    var body: some View {
        let pad = store.pad
        let kind = pad.focus?.kind ?? .weight
        let decimal = kind == .weight || kind == .distance
        let currentRPE = pad.focus.flatMap { store.set($0.exID, $0.setID)?.rpe }
        let stepText = switch kind {
        case .weight: Fmt.number(store.settings.unit.step)
        case .reps: "1"
        case .seconds: "15s"
        case .distance: "0.1"
        }

        VStack(spacing: 8) {
            HStack {
                Text(title)
                    .font(.text(14))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                Spacer()
                RaisedButton(title: "Done") { store.padDone() }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 2)

            if pad.showRPE {
                HStack(spacing: 4) {
                    ForEach(Self.rpeValues, id: \.self) { v in
                        let selected = currentRPE == v
                        Button { store.padSetRPE(v) } label: {
                            Text(Fmt.number(v))
                                .font(.text(14, selected ? .semibold : .medium).monospacedDigit())
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .foregroundStyle(selected ? Color.tallyOnKnob : Color.tallyMuted)
                                .background { if selected { Color.clear.knob(Capsule()) } }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("RPE \(Fmt.number(v))")
                    }
                }
                .padding(3)
                .well(Capsule())
                .transition(.opacity)
            }

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    digit("1"); digit("2"); digit("3")
                    key(text: "−" + stepText, a11y: "Minus \(stepText)") { store.padStep(-1) }
                }
                GridRow {
                    digit("4"); digit("5"); digit("6")
                    key(text: "+" + stepText, a11y: "Plus \(stepText)") { store.padStep(1) }
                }
                GridRow {
                    digit("7"); digit("8"); digit("9")
                    key(text: "RPE", a11y: "RPE", highlighted: pad.showRPE || currentRPE != nil) {
                        withAnimation(.snappy(duration: 0.2)) { store.pad.showRPE.toggle() }
                    }
                }
                GridRow {
                    digit(".")
                        .opacity(decimal ? 1 : 0)
                        .disabled(!decimal)
                    digit("0")
                    key(symbol: "delete.left", a11y: "Delete") { store.padBackspace() }
                    Button { store.padNext() } label: {
                        Text(store.padHasNext ? "Next" : "Done")
                            .font(.display(19))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(Dial.ctaLabel)
                            .background { CTAFill() }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PadKeyStyle())
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background {
            LinearGradient(colors: [Dial.wellTop, Dial.wellBottom], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .top) {
                    // inner shadow along the top edge: the pad sits recessed below the screen
                    LinearGradient(colors: [Dial.wellInner, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 8)
                }
                .overlay(alignment: .top) { Rectangle().fill(Color.tallyHairline).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var title: String {
        guard let f = store.pad.focus, let ex = store.exercise(f.exID),
              let i = ex.sets.firstIndex(where: { $0.id == f.setID }) else { return "" }
        let unit = store.settings.unit
        let field = switch f.kind {
        case .weight: "Weight (\(store.logType(ex.name).weightLabel(unit)))"
        case .reps: "Reps"
        case .seconds: "Time (type 130 for 1:30)"
        case .distance: "Distance (\(unit.distanceLabel))"
        }
        return "\(ex.name) · Set \(i + 1) · \(field)"
    }

    private func digit(_ c: Character) -> some View {
        key(text: String(c), a11y: c == "." ? "Decimal point" : String(c), large: true) { store.padKey(c) }
    }

    private func key(text: String? = nil, symbol: String? = nil, a11y: String,
                     large: Bool = false, highlighted: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 19, weight: .semibold))
                } else {
                    Text(text ?? "")
                        .font(large ? .display(26).monospacedDigit() : .text(15, .semibold).monospacedDigit())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(highlighted ? Color.tallyOnKnob : large ? Color.tallyInk : Color.tallyMuted)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                if highlighted { Color.clear.knob(shape) } else { Color.clear.raised(shape) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PadKeyStyle())
        .accessibilityLabel(a11y)
    }
}

private struct PadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
