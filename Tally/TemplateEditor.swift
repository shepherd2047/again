import SwiftUI

/// Working copy of a template being edited (or a new one).
struct TemplateDraft: Identifiable {
    var id: UUID
    var isNew: Bool
    var template: Template

    init(_ t: Template?) {
        template = t ?? Template(name: "")
        id = template.id
        isNew = t == nil
    }
}

struct TemplateEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var t: Template
    @State private var showPicker = false
    private let isNew: Bool
    @FocusState private var nameFocused: Bool

    init(draft: TemplateDraft) {
        _t = State(initialValue: draft.template)
        isNew = draft.isNew
    }

    private var trimmedName: String { t.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RaisedButton(title: "Cancel", color: .tallyMuted) { dismiss() }
                Spacer()
            }
            .frame(height: 44)
            .padding(.horizontal, 24)
            .padding(.top, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: isNew ? "New template" : "Edit template")
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                        .padding(.bottom, 18)

                    SectionLabel(text: "Name")
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                    TextField("Name, e.g. Push day", text: $t.name)
                        .font(.display(19))
                        .foregroundStyle(Color.tallyInk)
                        .tint(Color.tallyAccent)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .padding(.horizontal, 20)
                        .frame(height: 56)
                        .well(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .padding(.horizontal, 16)

                    SectionLabel(text: "Exercises", trailing: t.items.isEmpty ? nil : "\(t.items.count)")
                        .padding(.horizontal, 24)
                        .padding(.top, 30)
                        .padding(.bottom, 10)

                    VStack(spacing: 0) {
                        ForEach(Array($t.items.enumerated()), id: \.element.wrappedValue.id) { i, item in
                            if i > 0 { Hairline() }
                            itemRow(item)
                        }
                        if !t.items.isEmpty { Hairline() }
                        Button { showPicker = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                                Text("Add exercises").font(.text(15, .semibold))
                                Spacer()
                            }
                            .foregroundStyle(Color.tallyMuted)
                            .padding(.horizontal, 20)
                            .frame(height: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BigButton(title: "Save template", enabled: !trimmedName.isEmpty) {
                t.name = trimmedName
                store.upsertTemplate(t)
                dismiss()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .dialBackground()
        .presentationBackground { DialBackground() }
        .sheet(isPresented: $showPicker) {
            ExercisePicker { names in
                t.items += names.map { TemplateItem(exerciseName: $0, sets: 3) }
            }
        }
        .onAppear { if isNew { nameFocused = true } }
    }

    private func itemRow(_ item: Binding<TemplateItem>) -> some View {
        HStack(spacing: 8) {
            Button {
                withAnimation { t.items.removeAll { $0.id == item.wrappedValue.id } }
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(width: 26, height: 26)
                    .well(Circle())
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Remove \(item.wrappedValue.exerciseName)")

            Text(item.wrappedValue.exerciseName)
                .font(.text(15, .semibold))
                .foregroundStyle(Color.tallyInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            stepper(item)
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(minHeight: 60)
    }

    private func stepper(_ item: Binding<TemplateItem>) -> some View {
        HStack(spacing: 4) {
            roundButton("minus") { item.wrappedValue.sets = max(1, item.wrappedValue.sets - 1) }
                .accessibilityLabel("One set fewer")
            Text("\(item.wrappedValue.sets) sets")
                .font(.text(14, .semibold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
                .frame(minWidth: 50)
            roundButton("plus") { item.wrappedValue.sets = min(20, item.wrappedValue.sets + 1) }
                .accessibilityLabel("One more set")
        }
        .padding(3)
        .well(Capsule())
    }

    private func roundButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.tallyOnKnob)
                .frame(width: 34, height: 34)
                .knob(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
    }
}
