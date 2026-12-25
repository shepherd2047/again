import SwiftUI

/// Train tab (design/everyday, "Train"): the wordmark, one tap to start an empty workout (or to go back to
/// the one under way), what is up next, and the templates (T01-T03, T11).
struct StartView: View {
    @Environment(Store.self) private var store
    @State private var editing: TemplateDraft?
    @State private var path: [PreviewItem] = []
    @State private var showSettings = false

    var body: some View {
        let next = store.active == nil ? store.upNext() : nil
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Image("FigureStart")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: Page.isNarrow ? 266 : 332)
                        .frame(maxWidth: .infinity)
                        .frame(height: Page.isNarrow ? 197 : 246)
                        .background(Color.againFigurePanel, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .padding(.top, 6)
                        .padding(.bottom, 16)
                        .accessibilityHidden(true)
                    if let next {
                        row(next.template, saved: next.isSaved, detail: "Up next · " + Self.count(next.template))
                        BigButton(title: "Start empty workout", fill: .ink, action: startEmpty).padding(.top, 10)
                    } else {
                        startButton
                    }
                    templates(store.templates.filter { $0.id != next?.template.id }).padding(.top, 10)
                }
                .padding(.horizontal, Page.margin)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollsToTop()
            .dialBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PreviewItem.self) { TemplatePreview(item: $0) }
        }
        .fullScreenCover(item: $editing) { TemplateEditor(draft: $0) }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        #if DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-settings") { showSettings = true }
            if args.contains("-templateEditor"), let t = store.templates.first { editing = TemplateDraft(t) }
            if args.contains("-demoPreview"), let t = store.templates.first {
                path = [PreviewItem(template: t, isSaved: true)]
            }
        }
        #endif
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Image("Wordmark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 50)
                .foregroundStyle(Color.againAccent)
                .accessibilityLabel("Again")
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { showSettings = true } label: {
                HStack(spacing: 4) {
                    // At the largest text sizes the word no longer fits beside the wordmark.
                    let fits = ScreenFit.shared.factor <= 1.6
                    Image(systemName: "gearshape").font(.strong(fits ? 14 : 17))
                    if fits { Text("Settings").font(.strong(17)).lineLimit(1) }
                }
                .foregroundStyle(Color.againAccent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .accessibilityLabel("Settings")
        }
        .frame(minHeight: 57)
    }

    // MARK: Start

    private var startButton: some View {
        let live = store.active != nil
        return Button {
            if live { store.resumeWorkout() } else { startEmpty() }
        } label: {
            HStack(spacing: 17) {
                if !live { Image(systemName: "play.fill").font(.system(size: 14)) }
                Text(store.active.map { "Resume · \($0.name)" } ?? "Start empty workout").font(.display(17, .bold))
            }
            .foregroundStyle(Color.againOnKnob)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.againFill, in: RoundedRectangle(cornerRadius: 28))
            .contentShape(RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(PressStyle())
        .accessibilityHint(live ? "" : "Starts now. Add exercises as you go.")
    }

    private func startEmpty() { store.begin(name: Workout.defaultName(), items: []) }

    // MARK: Templates

    private func templates(_ list: [Template]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionBar(title: "Templates", button: "+ New", label: "New template") { editing = TemplateDraft(nil) }
            if store.templates.isEmpty {
                Text("Save a routine to repeat it next time.").font(.text(17)).foregroundStyle(Color.againMuted).frame(minHeight: 24).padding(.top, 8)
                BigButton(title: "Create template", fill: .ink) { editing = TemplateDraft(nil) }.padding(.top, 14)
            }
            ForEach(list) { row($0, saved: true, detail: Self.count($0)) }
        }
    }

    private static func count(_ t: Template) -> String {
        t.items.isEmpty ? "No exercises yet" : t.items.count == 1 ? "1 exercise" : "\(t.items.count) exercises"
    }

    /// The name opens the preview, the play button starts it.
    private func row(_ t: Template, saved: Bool, detail: String) -> some View {
        HStack(spacing: 8) {
            Button { path = [PreviewItem(template: t, isSaved: saved)] } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.name).font(.strong(17)).foregroundStyle(Color.againInk).multilineTextAlignment(.leading)
                    Text(detail).font(.text(14)).foregroundStyle(Color.againMuted)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 67, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the exercises, with Start and Edit.")
            Button { store.start(t) } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(t.items.isEmpty ? Color.againDisabled : Color.againAccent)
                    .frame(width: 44, height: 64)
                    .contentShape(Rectangle())
            }
            .disabled(t.items.isEmpty)
            .accessibilityLabel("Start \(t.name)")
        }
        .buttonStyle(RowPressStyle())
        .overlay(alignment: .bottom) { Hairline() }
    }
}
