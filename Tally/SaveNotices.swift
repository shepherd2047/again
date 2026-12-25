import SwiftUI

/// Above the tab bar, on every tab and page, while the latest changes are not on disk. Goes away by
/// itself once a write succeeds, also one that wasn't started here.
struct NotSavedBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        PairStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Changes not saved").font(.bounded(17, .regular)).foregroundStyle(Color.tallyInk)
                // It stays up, so with large text it leaves the room to the page.
                if !ScreenFit.isLarge {
                    Text("Keep the app open and try again.").font(.text(14)).foregroundStyle(Color.tallyMuted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if !ScreenFit.isLarge { Spacer(minLength: 8) }
            SheetTextButton(title: store.retrying ? "Saving…" : "Retry", enabled: !store.retrying, edge: .trailing) {
                Task { await store.retrySave() }
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(Color.tallySoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Some workouts, templates or exercises in the file can't be read. Comes by itself once, and from the row in History any time.
struct DamagedSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// How many the user has been told about, so that the sheet doesn't come up at every launch.
    static let toldKey = "damagedWorkoutsTold"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetHeading(title: store.damaged.onlyLive ? "Can’t open your current workout" : store.damaged.title, detail: store.damaged.detail)
                .padding(.bottom, 4)
            BigButton(title: "Done") { dismiss() }
        }
        .fittedSheet()
    }
}

extension Damaged {
    var onlyLive: Bool { live != nil && count == 1 }

    /// "2 workouts", "1 template": the kinds there are, with their numbers.
    private var kinds: [String] {
        [(workoutCount, "workout"), (templates.count, "template"), (exercises.count, "custom exercise")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
    }

    /// "1 template can’t be opened"; "3 items …" when there is more than one kind.
    var title: String { "\(kinds.count == 1 ? kinds[0] : "\(count) items") can’t be opened" }

    var detail: String {
        var parts: [String] = []
        if kinds.count > 1 { parts.append(kinds.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))) + ".") }
        if live != nil, count > 1 { parts.append("One of them is your current workout.") }
        parts.append("The saved data is damaged. It is kept as it is and included in every export.")
        // Without its log type, sets of an exercise show as weight and reps.
        let shown = exercises.isEmpty ? "." : ", but some may not show correctly."
        parts.append(kinds.count > 1 ? "Your other logged sets are kept\(shown)"
                     : workoutCount > 0 ? "Your other workouts are not affected." : "Your logged sets are all still here\(shown)")
        return parts.joined(separator: " ")
    }
}
