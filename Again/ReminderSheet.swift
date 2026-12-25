import SwiftUI

/// What the app says about rest reminders: why it wants them (S14), or that they are switched off (S15).
enum ReminderQuestion: String, Identifiable {
    case explain, off
    var id: String { rawValue }
}

/// The text and buttons, for a sheet of its own or a page of another.
struct ReminderPage: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let question: ReminderQuestion
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch question {
            case .explain:
                SheetHeading(title: "Rest reminders", detail: "Get a notification when rest ends while Again is in the background.")
                    .padding(.bottom, 4)
                BigButton(title: "Continue") {
                    done()
                    Task { await store.rest.allowReminders() }
                }
                BigButton(title: "Not now", fill: .ink, action: done)
            case .off:
                SheetHeading(title: "Notifications are off",
                             detail: "Rest still counts down in Again. Allow notifications in iPhone Settings for background reminders.")
                    .padding(.bottom, 4)
                BigButton(title: "Open Settings") {
                    done()
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                BigButton(title: "Done", fill: .ink, action: done)
            }
        }
    }
}

extension View {
    /// Shows the timer's question over the app; the workout behind it carries on.
    func restReminderQuestion(_ rest: RestTimer) -> some View {
        sheet(item: Binding(get: { rest.question }, set: { rest.question = $0 })) { q in
            ReminderPage(question: q) { rest.question = nil }.fittedSheet()
        }
    }
}
