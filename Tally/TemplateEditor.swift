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

    /// A new template that starts out as a copy (the last workout, offered as "Up next").
    init(copying t: Template) {
        template = Template(name: t.name, items: t.items)
        id = template.id
        isNew = true
    }
}

/// Template editor (design T05-T10, F01-F04). Everything happens on the draft; only Save writes,
/// to disk first, and a failed write leaves the draft on screen.
struct TemplateEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let isNew: Bool
    private let original: Template
    /// The template is gone, so the page that opened the editor should go too.
    var onDelete: () -> Void = {}
    @State private var t: Template
    @State private var showPicker = false
    @State private var panel: Panel?
    /// A new list to reorder each time, also while the last one is still closing.
    @State private var opened = 0
    @State private var removed: (item: TemplateItem, at: Int)?
    /// The name was typed and left, or saving was tried: from then on a blank one is an error.
    @State private var nameTouched: Bool
    @State private var busy = false
    @FocusState private var nameFocused: Bool

    enum Panel: Identifiable, Equatable {
        case sets(UUID), order, delete, leave, failed(deleting: Bool), readOnly(deleting: Bool), gone
        var id: String { "\(self)" }
    }

    init(draft: TemplateDraft, onDelete: @escaping () -> Void = {}) {
        _t = State(initialValue: draft.template)
        _nameTouched = State(initialValue: !draft.isNew)
        original = draft.template
        isNew = draft.isNew
        self.onDelete = onDelete
    }

    private var trimmedName: String { t.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedName.isEmpty && !t.items.isEmpty && !busy }
    private var nameError: String? {
        nameTouched && trimmedName.isEmpty && (!nameFocused || !isNew) ? "Enter a template name." : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SheetTextButton(title: "Cancel") { if t == original { dismiss() } else { panel = .leave } }
                Spacer()
                if !isNew { SheetTextButton(title: "Save", enabled: canSave, edge: .trailing, action: save) }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, Page.margin)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: isNew ? "New template" : "Edit template").padding(.top, 12)
                    NameField(label: "Template name", prompt: "Untitled", text: $t.name, error: nameError, focus: $nameFocused)
                        .padding(.top, 20)
                    exercisesHeading.padding(.top, isNew ? 0 : 6)
                    if t.items.isEmpty {
                        Text(isNew ? "Add at least one exercise to start." : "Add an exercise to save this template.")
                            .font(.text(17))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(minHeight: 24)
                            .padding(.top, isNew ? 0 : 8)
                    }
                    ForEach(t.items) { itemRow($0) }
                    if let removed {
                        UndoBar(message: "\(removed.item.exerciseName) removed") { undoRemove() }
                            .padding(.top, 14)
                            .task(id: removed.item.id) {
                                try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 60 : 5))
                                if !Task.isCancelled { withAnimation { self.removed = nil } }
                            }
                    }
                    BigButton(title: "+ Add exercises", fill: .ink) { nameFocused = false; showPicker = true }
                        .padding(.top, t.items.isEmpty && removed == nil ? 14 : 10)
                    if !isNew {
                        Button { nameFocused = false; panel = store.readOnlyReason == nil ? .delete : .readOnly(deleting: true) } label: {
                            Text("Delete template…")
                                .font(.strong(17))
                                .foregroundStyle(Color.tallyError)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPressStyle())
                        .padding(.top, 10)
                    }
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            if isNew {
                BigButton(title: "Save template", enabled: canSave, action: save)
                    .padding(.horizontal, Page.margin)
                    .padding(.vertical, 10)
            }
        }
        .dialBackground()
        .sheet(isPresented: $showPicker) {
            ExercisePicker(addingTo: trimmedName.isEmpty ? "new template" : trimmedName, already: t.items.map(\.exerciseName)) { names in
                t.items += names.map { TemplateItem(exerciseName: $0, sets: 3) }
                removed = nil
            }
        }
        .sheet(item: $panel) { panelView($0).id(opened) }
        .onAppear { if isNew, t.name.isEmpty { nameFocused = true } }
        .onChange(of: nameFocused) { _, on in if !on, !t.name.isEmpty { nameTouched = true } }
        .onChange(of: t.name) { _, new in if !new.isEmpty { nameTouched = true } }
    }

    private var exercisesHeading: some View {
        SectionBar(title: "Exercises", button: t.items.count > 1 ? "Reorder" : nil) { nameFocused = false; opened += 1; panel = .order }
    }

    private func itemRow(_ item: TemplateItem) -> some View {
        Button { nameFocused = false; panel = .sets(item.id) } label: { TemplateItemRow(item: item) }
            .buttonStyle(RowPressStyle())
            .accessibilityHint("Change the number of sets, or remove it")
    }

    // MARK: Sheets

    @ViewBuilder
    private func panelView(_ p: Panel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch p {
            case .sets(let id):
                if let i = t.items.firstIndex(where: { $0.id == id }) { setsPanel(i) }
            case .order:
                OrderList(items: t.items, name: \.exerciseName, cancel: { panel = nil }) { t.items = $0; panel = nil }
            case .delete:
                SheetHeading(title: "Delete \(original.name)?", detail: "Your workout history and current session will stay.")
                    .padding(.bottom, 4)
                BigButton(title: "Delete template", fill: .destructive, enabled: !busy) { delete() }
                BigButton(title: "Cancel", fill: .ink, enabled: !busy) { panel = nil }
            case .leave:
                SheetHeading(title: "Discard changes?", detail: isNew ? "This template has not been saved."
                             : "The saved version of \(original.name) will stay unchanged.")
                    .padding(.bottom, 4)
                BigButton(title: "Discard changes", fill: .destructive) { panel = nil; dismiss() }
                BigButton(title: "Keep editing", fill: .ink) { panel = nil }
            case .failed(let deleting):
                SheetHeading(title: deleting ? "Couldn’t delete template" : "Couldn’t save template",
                             detail: deleting ? "\(original.name) is still here. Try again or keep it."
                             : "Your edits are still here. Try again or keep editing.")
                    .padding(.bottom, 4)
                BigButton(title: "Retry", enabled: !busy) { if deleting { delete() } else { save() } }
                BigButton(title: "Keep editing", fill: .ink, enabled: !busy) { panel = nil }
            case .readOnly(let deleting):
                // Trying would fail every time, so there is nothing to retry.
                SheetHeading(title: deleting ? "Can’t delete this template" : "Can’t save this template",
                             detail: store.readOnlyReason)
                    .padding(.bottom, 4)
                BigButton(title: "Keep editing") { panel = nil }
            case .gone:
                SheetHeading(title: "Can’t save this template", detail: "\(original.name) was deleted.")
                    .padding(.bottom, 4)
                BigButton(title: "Back") { panel = nil; onDelete(); dismiss() }
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled(busy)
    }

    @ViewBuilder
    private func setsPanel(_ i: Int) -> some View {
        let item = t.items[i]
        SheetHeading(title: item.exerciseName)
        HStack {
            stepButton("minus", "One set fewer", enabled: item.sets > 1) { t.items[i].sets = max(1, item.sets - 1) }
            Spacer()
            Text(TemplateItemRow.sets(item.sets))
                .font(.display(17, .bold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
            Spacer()
            stepButton("plus", "One more set", enabled: item.sets < 20) { t.items[i].sets = min(20, item.sets + 1) }
        }
        BigButton(title: "Done") { panel = nil }
        BigButton(title: "Remove exercise", fill: .ink) {
            panel = nil
            withAnimation(.easeOut(duration: 0.2)) {
                removed = (item, i)
                t.items.removeAll { $0.id == item.id }
            }
        }
    }

    private func stepButton(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(enabled ? Color.tallyAccent : Color.tallyDisabled)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: Changes

    private func undoRemove() {
        guard let r = removed else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            t.items.insert(r.item, at: min(r.at, t.items.count))
            removed = nil
        }
    }

    private func save() {
        nameTouched = true
        guard canSave else { return }
        nameFocused = false
        guard store.readOnlyReason == nil else { return panel = .readOnly(deleting: false) }
        t.name = trimmedName
        busy = true
        Task {
            let ok = await store.saveTemplate(t, isNew: isNew)
            busy = false
            if ok {
                panel = nil
                dismiss()
            } else {
                // Deleted while this waited: a Retry could not work.
                panel = isNew || store.templates.contains { $0.id == t.id } ? .failed(deleting: false) : .gone
            }
        }
    }

    private func delete() {
        busy = true
        Task {
            let ok = await store.deleteTemplate(original.id)
            busy = false
            if ok { panel = nil; onDelete(); dismiss() } else { panel = .failed(deleting: true) }
        }
    }
}

/// "Bench Press / Barbell · Chest / 3 sets", in the editor and the preview.
struct TemplateItemRow: View {
    @Environment(Store.self) private var store
    let item: TemplateItem

    static func sets(_ n: Int) -> String { n == 1 ? "1 set" : "\(n) sets" }

    var body: some View {
        let info = store.info(item.exerciseName)
        let kind = [info?.equipment?.rawValue, info?.bodyPart?.rawValue].compactMap { $0 }.joined(separator: " · ")
        TwoSided(title: item.exerciseName, detail: kind, value: Self.sets(item.sets))
    }
}
