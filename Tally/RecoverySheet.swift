import SwiftUI

/// The save file could not be opened (design E12, S16). It has been kept; the app shows and writes
/// nothing until it opens, or until the user starts empty next to a damaged one.
struct RecoverySheet: View {
    @Environment(Store.self) private var store
    @State private var options = false
    /// Kept from when the sheet opened, so its text stands while the sheet leaves.
    @State private var damaged = false
    @State private var failedAgain = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.recovery == .newer {
                // Reading it again can't help, only an update can.
                SheetHeading(title: "Can’t open workouts", detail: "They were saved by a newer version of the app. Update the app to open them. Your local file has been kept. It may contain private workout data.")
                    .padding(.bottom, 4)
                share(store.originalFile)
            } else if options {
                let original = store.originalFile
                SheetHeading(title: "Keep a copy", detail: original == nil
                             ? "The file can’t be read right now, so it can’t be shared. Go back and try again. No workouts will be changed."
                             : "Save the original file before retrying. It may contain private workout data. No workouts will be changed.")
                    .padding(.bottom, 4)
                share(original)
                BigButton(title: "Back", fill: .ink) { options = false }
                if damaged {
                    QuietButton(title: "Start with an empty history", color: .tallyAccent) { store.startEmpty() }
                }
            } else {
                SheetHeading(title: failedAgain ? "Still can’t open workouts" : "Can’t open workouts",
                             detail: "Your local file has been kept. Retry before making changes.")
                    .padding(.bottom, 4)
                BigButton(title: "Retry") {
                    store.reload()
                    failedAgain = store.recovery != nil
                }
                BigButton(title: "View recovery options", fill: .ink) { options = true }
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled()
        .onAppear { if case .damaged(_?) = store.recovery { damaged = true } }
    }

    @ViewBuilder
    private func share(_ original: URL?) -> some View {
        if let original {
            ShareLink(item: original) {
                Text("Share original file").modifier(BigButtonLabel())
            }
            .buttonStyle(PressStyle())
        } else {
            BigButton(title: "Share original file", enabled: false) {}
        }
    }
}
