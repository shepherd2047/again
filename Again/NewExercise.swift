import SwiftUI

/// A list of choices in a bottom sheet (A06-A08). It scrolls when it is taller than the screen.
struct ChoiceSheet<T: Hashable>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let options: [(T, String)]
    let selection: T
    let pick: (T) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeading(title: title).padding(.bottom, 10)
                ForEach(options, id: \.0) { value, name in
                    SheetRow(title: name, checked: value == selection) { pick(value); dismiss() }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 27)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(68 + CGFloat(options.count) * 60)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .presentationBackground(Color.againSheet)
    }
}

/// New exercise (A04, A08, A09). It is on disk before the picker selects it; a name that is taken
/// offers the exercise that has it instead of a second one.
struct NewExerciseView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    @State var bodyPart: BodyPart?
    @State var equipment: Equipment?
    /// The name to select, and whether it is new.
    let onDone: (String, Bool) -> Void
    @State private var logType: LogType = .weightReps
    @State private var choice: Choice?
    @State private var failed = false
    @State private var busy = false
    @FocusState private var nameFocused: Bool

    private enum Choice: String, Identifiable {
        case logType, bodyPart, equipment
        var id: String { rawValue }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let taken = busy ? nil : store.existingExercise(name)
        VStack(spacing: 0) {
            HStack { BackButton { dismiss() }; Spacer() }
                .padding(.horizontal, 22)
                .padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "New exercise").padding(.top, 12)
                    NameField(label: "Exercise name", text: $name, error: taken.map(message), focus: $nameFocused)
                        .padding(.top, 20)
                        .padding(.bottom, 4)
                    row("Record as", logType.title) { choice = .logType }
                    row("Body part", bodyPart?.rawValue ?? "Unspecified") { choice = .bodyPart }
                    row("Equipment", equipment?.rawValue ?? "Unspecified") { choice = .equipment }
                    Text("This determines which values you log for each set.")
                        .font(.text(17, .regular)).lineSpacing(3).foregroundStyle(Color.againMuted)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 10) {
                BigButton(title: "Create exercise", enabled: !trimmed.isEmpty && taken == nil && !busy, action: create)
                if let taken, !taken.isHidden {
                    BigButton(title: "Use existing exercise", fill: .ink) { onDone(taken.name, false); dismiss() }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if name.isEmpty { nameFocused = true } }
        .sheet(item: $choice) { c in
            switch c {
            case .logType:
                ChoiceSheet(title: "Record as", options: LogType.creatable.map { ($0, $0.title) }, selection: logType) { logType = $0 }
            case .bodyPart:
                ChoiceSheet(title: "Body part", options: [(nil, "Unspecified")] + BodyPart.allCases.map { ($0, $0.rawValue) },
                            selection: bodyPart) { bodyPart = $0 }
            case .equipment:
                ChoiceSheet(title: "Equipment", options: [(nil, "Unspecified")] + Equipment.allCases.map { ($0, $0.rawValue) },
                            selection: equipment) { equipment = $0 }
            }
        }
        .sheet(isPresented: $failed) {
            VStack(alignment: .leading, spacing: 10) {
                if let reason = store.readOnlyReason {
                    // Trying would fail every time, so there is nothing to retry.
                    SheetHeading(title: "Can’t save exercise", detail: reason).padding(.bottom, 4)
                    BigButton(title: "Back") { failed = false }
                } else {
                    SheetHeading(title: "Couldn’t save exercise", detail: "Your details are still here. Try again or keep editing.")
                        .padding(.bottom, 4)
                    BigButton(title: "Retry", enabled: !busy, action: create)
                    BigButton(title: "Keep editing", fill: .ink, enabled: !busy) { failed = false }
                }
            }
            .fittedSheet()
        }
    }

    private func message(_ e: ExerciseInfo) -> String {
        if e.isHidden { return Store.removedMessage(e.name) }
        // An alias has another name: say which exercise it is.
        let same = e.name.lowercased().filter { !$0.isWhitespace } == trimmed.lowercased().filter { !$0.isWhitespace }
        return same ? "\(e.name) already exists." : "\(trimmed) already exists as \(e.name)."
    }

    private func row(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button { nameFocused = false; action() } label: {
            PairStack(spacing: 10) {
                Text(title).font(.strong(17)).foregroundStyle(Color.againInk)
                if !ScreenFit.isLarge { Spacer(minLength: 0) }
                HStack(spacing: 5) {
                    Text(value).font(.text(16))
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.againAccent)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .combine)
    }

    private func create() {
        guard !busy, !trimmed.isEmpty else { return }
        nameFocused = false
        busy = true
        let info = ExerciseInfo(name: trimmed, bodyPart: bodyPart, equipment: equipment, logType: logType)
        Task {
            let ok = await store.createExercise(info)
            if ok {
                failed = false
                onDone(store.existingExercise(info.name)?.name ?? info.name, true)
                dismiss()
            } else {
                busy = false
                // Taken while this waited: the form says so and offers the one that has the name.
                failed = store.existingExercise(info.name) == nil
            }
        }
    }
}

private extension LogType {
    /// In the design's order.
    static let creatable: [LogType] = [.weightReps, .reps, .duration, .distanceDuration, .weightedBodyweight, .assistedBodyweight]
}
