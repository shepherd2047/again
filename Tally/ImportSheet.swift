import SwiftUI
import UniformTypeIdentifiers

// MARK: - Store

extension Store {
    /// Reads a CSV export and works out what it would add. Nothing is saved.
    func planImport(_ text: String, options: CSVImport.Options) throws -> ImportPlan {
        try CSVImport.plan(text, options: options,
                           lookup: { Library.byKey[$0] },
                           customNames: Set(customExercises.map(\.id)),
                           existingStarts: Set(finished.filter { $0.sample != true }.map(\.start)))
    }

    /// Saves an import: the new workouts, the exercises it needs, and the file's weight unit.
    /// Sample workouts are removed first when asked. Workouts already present are never doubled.
    func applyImport(_ plan: ImportPlan, unit: WeightUnit, clearSamples: Bool) {
        var all = finished
        if clearSamples { all.removeAll { $0.sample == true } }
        let ids = Set(all.map(\.id))
        all.append(contentsOf: plan.workouts.filter { !ids.contains($0.id) })
        all.sort { $0.start < $1.start }
        let newCustom = plan.newCustom.filter { info($0.name) == nil }
        if !newCustom.isEmpty { customExercises.append(contentsOf: newCustom) }
        settings.unit = unit
        finished = all
    }

    var importedCount: Int { finished.filter { $0.imported == true }.count }
}

/// The text of a picked file, wrapped so it can drive `.sheet(item:)`.
struct ImportFile: Identifiable {
    let id = UUID()
    let name: String
    let text: String

    static let types: [UTType] = [.commaSeparatedText, .plainText, .text]

    /// Reads a file handed over by the document picker.
    static func read(_ url: URL) throws -> ImportFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return ImportFile(name: url.lastPathComponent, text: text)
    }
}

// MARK: - Sheet

/// Review step for an import: what's in the file, which unit it uses, how exercises map,
/// and whether to drop the sample workouts. Nothing is saved until "Import".
struct ImportSheet: View {
    let file: ImportFile
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var unit: WeightUnit = .lb
    @State private var miles = true
    @State private var clearSamples = true
    @State private var result: Result<ImportPlan, Error>?
    @State private var showMatches = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    ScreenTitle(text: "Import")
                    Spacer()
                    RaisedButton(title: "Cancel") { dismiss() }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)

                Text(file.name)
                    .font(.text(13))
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)

                switch result {
                case .some(.success(let plan)): content(plan)
                case .some(.failure(let error)):
                    Text(error.localizedDescription)
                        .font(.text(15))
                        .foregroundStyle(Color.tallyInk)
                        .padding(24)
                case .none:
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .dialBackground()
        .presentationBackground { DialBackground() }
        .safeAreaInset(edge: .bottom) {
            if case .some(.success(let plan)) = result, !plan.workouts.isEmpty {
                BigButton(title: "Import \(count(plan.workouts.count, "workout"))") {
                    store.applyImport(plan, unit: unit, clearSamples: clearSamples && store.hasSampleData)
                    store.tab = .history
                    dismiss()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .task { replan() }
        .onChange(of: unit) { miles = unit == .lb; replan() }
        .onChange(of: miles) { replan() }
    }

    private func replan() {
        let opts = CSVImport.Options(weightUnit: unit, distanceInMiles: miles)
        result = Result(catching: { try store.planImport(file.text, options: opts) })
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ plan: ImportPlan) -> some View {
        group("In this file", note: plan.duplicates > 0
              ? "\(count(plan.duplicates, "workout")) already in Again \(plan.duplicates == 1 ? "is" : "are") skipped, so importing the same file again never doubles up."
              : nil) {
            valueRow("Workouts", Fmt.grouped(Double(plan.workouts.count)))
            Hairline()
            valueRow("Dates", dateRange(plan))
            Hairline()
            valueRow("Sets", Fmt.grouped(Double(plan.setCount)))
            if plan.duplicates > 0 {
                Hairline()
                valueRow("Already in Again", Fmt.grouped(Double(plan.duplicates)))
            }
        }

        group("Units", note: unitNote(plan)) {
            inlineRow("Weights") {
                CapsuleSegments(options: [(WeightUnit.kg, "kg"), (.lb, "lb")], selection: $unit, height: 32)
                    .frame(width: 128)
            }
            Hairline()
            inlineRow("Distances") {
                CapsuleSegments(options: [(false, "km"), (true, "mi")], selection: $miles, height: 32)
                    .frame(width: 128)
            }
        }

        group("Exercises", note: "Names that match Again’s library join it, so their history, records and hints line up. The rest are added as your own exercises.") {
            valueRow("Matched to the library", "\(plan.matched.count)")
            Hairline()
            valueRow("Added as your own", "\(plan.custom.count)")
            Hairline()
            Button { withAnimation(.snappy(duration: 0.25)) { showMatches.toggle() } } label: {
                HStack {
                    label(showMatches ? "Hide names" : "Show names")
                    Spacer()
                    Image(systemName: showMatches ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.tallyMuted)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showMatches { nameList(plan) }
        }

        if store.hasSampleData {
            group("Sample workouts", note: clearSamples
                  ? "The sample workouts are removed, so History and Progress show only your own."
                  : "Sample workouts stay next to yours. You can clear them later in Settings.") {
                inlineRow("Sample data") {
                    CapsuleSegments(options: [(true, "Remove"), (false, "Keep")], selection: $clearSamples, height: 32)
                        .frame(width: 168)
                }
            }
        }
    }

    private func nameList(_ plan: ImportPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(plan.matched.keys.sorted(), id: \.self) { name in
                pairRow(name, plan.matched[name] ?? "")
            }
            ForEach(plan.custom.sorted(), id: \.self) { name in
                pairRow(name, "your own")
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private func pairRow(_ from: String, _ to: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(from).font(.text(14)).foregroundStyle(Color.tallyInk)
            Spacer(minLength: 8)
            Text(to).font(.text(14)).foregroundStyle(Color.tallyMuted).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 5)
    }

    // MARK: Text

    private func count(_ n: Int, _ noun: String) -> String {
        n == 1 ? "1 \(noun)" : "\(Fmt.grouped(Double(n))) \(noun)s"
    }

    private func dateRange(_ plan: ImportPlan) -> String {
        guard let a = plan.first, let b = plan.last else { return "–" }
        let f = Date.FormatStyle().day().month(.abbreviated).year()
        return a.formatted(f) + " – " + b.formatted(f)
    }

    /// The file doesn't say its unit, so show one recent lift in the chosen unit to check against.
    private func unitNote(_ plan: ImportPlan) -> String {
        let base = "The file doesn’t say which unit it uses. Pick the one you logged in; Again will show weights in it too."
        for w in plan.workouts.reversed() {
            for e in w.exercises where store.logType(e.name) == .weightReps {
                if let s = e.sets.first(where: { ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }) {
                    return base + " Check: your last \(e.name.lowercased()) would read \(Lift.text(s, .weightReps, unit))."
                }
            }
        }
        return base
    }

    // MARK: Building blocks (same look as Settings)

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

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            label(title)
            Spacer(minLength: 8)
            Text(value)
                .font(.text(15))
                .monospacedDigit()
                .foregroundStyle(Color.tallyMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 52)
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
}
