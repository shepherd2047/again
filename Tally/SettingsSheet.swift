import SwiftUI

/// Settings, opened from the gear on the Start screen. Every change is saved at once.
struct SettingsSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var confirmClear = false
    @State private var pickingFile = false
    @State private var importFile: ImportFile?
    @State private var importError: String?

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    ScreenTitle(text: "Settings")
                    Spacer()
                    RaisedButton(title: "Done") { dismiss() }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)

                group("You", note: "Your name and goal are used for the greeting and the goal line on the Dashboard.") {
                    inlineRow("Name") {
                        TextField("Optional", text: $store.settings.name)
                            .font(.text(15))
                            .foregroundStyle(Color.tallyInk)
                            .tint(Color.tallyAccent)
                            .multilineTextAlignment(.trailing)
                            .textContentType(.givenName)
                            .submitLabel(.done)
                            .padding(.trailing, 8)
                    }
                    Hairline()
                    stackedRow("Workouts per week") {
                        CapsuleSegments(options: (1...7).map { ($0, "\($0)") },
                                        selection: $store.settings.weeklyGoal, height: 32)
                    }
                }

                group("Weights") {
                    inlineRow("Unit") {
                        CapsuleSegments(options: [(WeightUnit.kg, "kg"), (.lb, "lb")],
                                        selection: $store.settings.unit, height: 32)
                            .frame(width: 128)
                    }
                }

                group("Workout", note: "The rest timer starts after you log a set. “Last time” is where the hints next to each set come from.") {
                    stackedRow("Rest timer") {
                        CapsuleSegments(options: [(0, "Off"), (60, "1:00"), (90, "1:30"), (120, "2:00"), (180, "3:00")],
                                        selection: $store.settings.restSeconds, height: 32)
                    }
                    Hairline()
                    stackedRow("Last time shows") {
                        CapsuleSegments(options: [(LastTimeMode.any, "Any workout"), (.sameName, "Same-named workout")],
                                        selection: $store.settings.lastTime, height: 32)
                    }
                }

                group("App") {
                    inlineRow("Appearance") {
                        CapsuleSegments(options: [(Appearance.system, "Auto"), (.light, "Light"), (.dark, "Dark")],
                                        selection: $store.settings.appearance, height: 32)
                            .frame(width: 204)
                    }
                }

                group("Your data", note: dataNote) {
                    if let exportURL {
                        ShareLink(item: exportURL) { actionRow("Export all workouts", value: "JSON", symbol: "square.and.arrow.up") }
                            .buttonStyle(.plain)
                    } else {
                        actionRow("Export all workouts", value: "JSON", symbol: "square.and.arrow.up").opacity(0.35)
                    }
                    Hairline()
                    Button { pickingFile = true } label: {
                        actionRow("Import workouts", value: "CSV", symbol: "square.and.arrow.down")
                    }
                    .buttonStyle(.plain)
                    Hairline()
                    Button {
                        if store.hasSampleData { confirmClear = true } else { withAnimation { store.addSampleData() } }
                    } label: {
                        actionRow(store.hasSampleData ? "Clear sample data" : "Add sample workouts",
                                  value: nil, symbol: store.hasSampleData ? "trash" : "plus")
                    }
                    .buttonStyle(.plain)
                }

                Text("Your workouts stay on this iPhone.")
                    .font(.text(13))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .dialBackground()
        .presentationBackground { DialBackground() }
        .confirmationDialog("Clear sample data?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear sample workouts", role: .destructive) { withAnimation { store.clearSampleData() } }
        } message: {
            Text("Only the sample workouts are removed. Workouts you logged yourself stay.")
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: ImportFile.types) { result in
            do { importFile = try ImportFile.read(result.get()) } catch { importError = error.localizedDescription }
        }
        .sheet(item: $importFile) { ImportSheet(file: $0) }
        .alert("Couldn’t open the file", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .onAppear { exportURL = store.exportFile() }
        .onChange(of: store.finished) { exportURL = store.exportFile() }
    }

    private var dataNote: String {
        let n = store.finished.count
        let export = "Export saves \(n == 1 ? "1 workout" : "\(n) workouts"), templates and settings as one JSON file."
        let sample = store.hasSampleData
            ? "Sample workouts are marked as samples. Clearing removes only them; your own workouts stay."
            : "Sample workouts fill History and Progress with about ten weeks of examples. You can clear them any time."
        let imported = store.importedCount
        let importNote = imported > 0
            ? "\(imported == 1 ? "1 workout" : "\(imported) workouts") came from an import. Importing a file again skips workouts already here."
            : "Import reads a CSV export from another workout app: one row per set, with date, exercise, weight and reps."
        return export + " " + importNote + " " + sample
    }

    // MARK: Building blocks

    private func group<Content: View>(_ title: String, note: String? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: title)
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            VStack(spacing: 0) { content() }
                .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
            if let note {
                Text(note)
                    .font(.text(13))
                    .foregroundStyle(Color.tallyMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
            }
        }
        .padding(.top, 28)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.text(15, .semibold))
            .foregroundStyle(Color.tallyInk)
            .lineLimit(1)
    }

    private func inlineRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            label(title)
            Spacer(minLength: 8)
            control()
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .frame(minHeight: 60)
    }

    private func stackedRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            label(title).padding(.horizontal, 8)
            control()
        }
        .padding(.horizontal, 12)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionRow(_ title: String, value: String?, symbol: String) -> some View {
        HStack(spacing: 8) {
            label(title)
            Spacer(minLength: 8)
            if let value {
                Text(value).font(.text(15)).foregroundStyle(Color.tallyMuted)
            }
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.tallyMuted)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}
