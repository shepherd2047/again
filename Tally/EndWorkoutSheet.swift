import SwiftUI

/// Ends the live workout (design E01-E04, E06, E09, E10): asks, writes, and only then lets go. While it
/// writes nothing can be tapped or swiped away; a failed write keeps every set and offers Retry.
struct EndWorkoutSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: EndingRequest
    /// Filled once the workout is on disk; the caller shows its summary after this sheet.
    @Binding var saved: Workout?

    private enum Phase { case ask, discard, saving, failed }
    @State private var phase: Phase = .ask
    /// What a retry repeats.
    @State private var discarding = false
    /// Kept from when the sheet opened, so its text stands while the sheet leaves.
    @State private var workout: Workout?

    var body: some View {
        let w = workout ?? store.active ?? Workout(name: "", start: .now)
        let logged = w.loggedSetCount
        VStack(alignment: .leading, spacing: 10) {
            switch phase {
            case .ask:
                if case .replace(let name, _) = request {
                    heading("Start \(name)?", "Replacing \(w.name) will discard \(logged == 0 ? "it. Nothing is logged in it yet." : "its \(logged == 1 ? "1 logged set" : "\(logged) logged sets").")")
                    BigButton(title: "Discard and start", fill: .destructive) { run(discard: true) }
                    BigButton(title: "Keep \(w.name)", fill: .ink) { dismiss() }
                } else if logged > 0, let reason = store.readOnlyReason {
                    // Trying would fail every time, so there is nothing to retry.
                    heading("Can’t save this workout", reason)
                    BigButton(title: "Back to workout") { dismiss() }
                } else {
                    ask(w, logged: logged, planned: w.plannedSetCount)
                }
            case .discard:
                heading("Discard \(w.name)?", logged == 1 ? "The 1 logged set will be lost. This cannot be undone."
                    : "All \(logged) logged sets will be lost. This cannot be undone.")
                BigButton(title: "Discard workout", fill: .destructive) { run(discard: true) }
                BigButton(title: "Keep training", fill: .ink) { dismiss() }
            case .saving:
                heading(discarding ? "Discarding \(w.name)" : "Finishing \(w.name)", nil)
                Text(discarding ? "Discarding…" : "Saving \(sets(logged))…")
                    .font(.strong(17))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .raised(RoundedRectangle(cornerRadius: 28))
            case .failed:
                heading(discarding ? "Couldn’t discard workout" : "Couldn’t save workout",
                        logged == 0 ? "Nothing was changed. Try again or return to your workout."
                            : logged == 1 ? "Your logged set is still here. Try again or return to your workout."
                            : "Your \(logged) logged sets are still here. Try again or return to your workout.")
                BigButton(title: "Retry") { run(discard: discarding) }
                BigButton(title: "Back to workout", fill: .ink) { dismiss() }
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled(phase == .saving)
        .onAppear {
            guard workout == nil else { return }
            begin()
        }
        // Asked something else while the sheet was still closing: the same sheet comes back, so it starts over.
        .onChange(of: request.id) { begin() }
    }

    @ViewBuilder
    private func ask(_ w: Workout, logged: Int, planned: Int) -> some View {
        if logged == 0 {
            heading("No sets logged", "Log a set to save this workout.")
            BigButton(title: "Discard workout", fill: .destructive) { run(discard: true) }
            BigButton(title: "Keep training", fill: .ink) { dismiss() }
        } else if logged == planned {
            heading(logged == 1 ? "1 set logged" : "All \(logged) sets logged", "Save \(w.name) to your history.")
            BigButton(title: "Save \(sets(logged))") { run(discard: false) }
            BigButton(title: "Keep training", fill: .ink) { dismiss() }
        } else {
            title("Finish workout?")
            Text("\(logged) of \(planned) sets")
                .font(.display(33, .bold).monospacedDigit())
                .tracking(-1.32)
                .foregroundStyle(Color.tallyInk)
                .padding(.top, 6)
            detail("Only the \(logged == 1 ? "1 logged set" : "\(logged) logged sets") will be saved. The \(planned - logged == 1 ? "remaining set" : "\(planned - logged) remaining sets") will be left out.")
                .padding(.bottom, 4)
            BigButton(title: "Save \(sets(logged))") { run(discard: false) }
            BigButton(title: "Keep training", fill: .ink) { dismiss() }
            Button { phase = .discard } label: {
                Text("Discard workout…")
                    .font(.strong(17))
                    .foregroundStyle(Color.tallyError)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
        }
    }

    private func begin() {
        workout = store.active
        discarding = false
        if case .discard = request, (store.active?.loggedSetCount ?? 0) > 0 { phase = .discard } else { phase = .ask }
    }

    /// Writes first, then leaves. A second tap can't start a second write: the button is gone.
    private func run(discard: Bool) {
        guard phase != .saving else { return }
        discarding = discard
        phase = .saving
        Task {
            if discard {
                let ok = if case .replace(let name, let items) = request {
                    await store.replace(name: name, items: items)
                } else {
                    await store.discard()
                }
                if ok { dismiss() } else { phase = .failed }
            } else if let w = await store.finish() {
                saved = w
                dismiss()
            } else {
                phase = .failed
            }
        }
    }

    private func sets(_ n: Int) -> String { n == 1 ? "1 set" : "\(n) sets" }

    @ViewBuilder
    private func heading(_ text: String, _ more: String?) -> some View {
        title(text)
        if let more { detail(more).padding(.bottom, 4) }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.display(21, .bold))
            .tracking(-0.52)
            .foregroundStyle(Color.tallyInk)
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.text(17))
            .lineSpacing(3)
            .foregroundStyle(Color.tallyMuted)
    }
}
