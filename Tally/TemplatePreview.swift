import SwiftUI

/// What a template will start (design T04, T12): its exercises and planned sets, Edit and Start.
/// Pushed from the Train tab. A saved template is read from the store, so an edit shows at once.
struct TemplatePreview: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: PreviewItem
    @State private var editing: TemplateDraft?

    private var template: Template {
        item.isSaved ? store.templates.first { $0.id == item.id } ?? item.template : item.template
    }

    var body: some View {
        let t = template
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                        Text("Train").font(.strong(17))
                    }
                    .foregroundStyle(Color.tallyAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .accessibilityLabel("Back to Train")
                Spacer()
                if !t.items.isEmpty { SheetTextButton(title: item.isSaved ? "Edit" : "Save", edge: .trailing, action: edit) }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, Page.margin)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: t.name).padding(.top, 12)
                    if t.items.isEmpty {
                        Text("No exercises yet.").font(.text(17)).foregroundStyle(Color.tallyMuted).frame(minHeight: 24).padding(.top, 20)
                        BigButton(title: "Edit template", fill: .ink, action: edit).padding(.top, 14)
                    } else {
                        Text(Self.summary(t)).font(.text(14).monospacedDigit()).foregroundStyle(Color.tallyMuted).frame(minHeight: 19).padding(.top, 20)
                        SectionLabel(text: "Exercises").padding(.top, 20).padding(.bottom, 10)
                        ForEach(t.items) { TemplateItemRow(item: $0) }
                    }
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)

            BigButton(title: "Start workout", enabled: !t.items.isEmpty) { store.start(t) }
                .padding(.horizontal, Page.margin)
                .padding(.vertical, 10)
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { store.trainPageOpen = true }
        .onDisappear { store.trainPageOpen = false }
        .fullScreenCover(item: $editing) { d in
            TemplateEditor(draft: d) { dismiss() }
        }
    }

    private func edit() { editing = item.isSaved ? TemplateDraft(template) : TemplateDraft(copying: template) }

    static func summary(_ t: Template) -> String {
        let n = t.items.count, sets = t.items.reduce(0) { $0 + $1.sets }
        return "\(n) \(n == 1 ? "exercise" : "exercises") · \(sets) planned \(sets == 1 ? "set" : "sets")"
    }
}

/// A template to look at before starting it. Not saved yet when it is the last workout, offered again.
struct PreviewItem: Identifiable, Hashable {
    var template: Template
    var isSaved: Bool
    var id: UUID { template.id }
}
