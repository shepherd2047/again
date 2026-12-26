import SwiftUI
import UserNotifications

/// Rest countdown anchored to the set that started it. Based on an end date,
/// so it stays correct while the app is in the background.
@Observable @MainActor
final class RestTimer {
    private(set) var anchor: UUID?
    private(set) var total: TimeInterval = 90
    private(set) var endDate: Date? { didSet { if endDate != oldValue { onChange?() } } }
    private(set) var pausedRemaining: TimeInterval? { didSet { if pausedRemaining != oldValue { onChange?() } } }
    /// When the last rest ran out on its own (not skipped). The workout bar on the other
    /// tabs uses it to say "Rest over" for a while.
    private(set) var finishedAt: Date?
    /// The set whose rest ran out on its own: the workout page shows it until the next set is logged.
    /// Never saved.
    private(set) var overAnchor: UUID?
    /// When that rest ended; the workout counts up from here.
    private(set) var overSince: Date?

    /// What this rest started with; Restart goes back to it.
    private(set) var initial: TimeInterval = 90
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Told when the rest starts, stops or gets another end, so it can be saved.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Reminders were looked at in this run. Also set by DEBUG screenshot runs and tests, so that
    /// no question covers the screen.
    @ObservationIgnored var askedPermission = false
    /// The question on screen about reminders while the app is in the background.
    var question: ReminderQuestion?

    private static let notificationID = "again.rest"
    /// Everything a cancelled rest takes back, also a reminder an older build scheduled.
    static let reminderIDs = [notificationID, LegacyNames.restNotification]

    /// A reminder left by an older build would ring on top of this one's, or after its rest was stopped.
    init() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [LegacyNames.restNotification])
        center.removeDeliveredNotifications(withIdentifiers: [LegacyNames.restNotification])
    }

    var isActive: Bool { anchor != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var isOver: Bool { !isActive && overAnchor != nil }

    /// True for a minute after a rest ran out on its own, until the next rest starts.
    func finishedRecently(at now: Date = .now) -> Bool {
        guard !isActive, let f = finishedAt else { return false }
        return now.timeIntervalSince(f) < 60
    }

    /// Clears the other tabs' "Rest over" once the user is back on the workout. The workout's own stays.
    func acknowledgeFinish() { finishedAt = nil }

    /// Whole seconds since the rest ran out.
    func overFor(at now: Date = .now) -> Int { max(0, Int(now.timeIntervalSince(overSince ?? now))) }

    /// Takes the rest that ran out off the screen, everywhere.
    func dismissOver() {
        overAnchor = nil
        overSince = nil
        finishedAt = nil
    }

    func remaining(at now: Date = .now) -> TimeInterval {
        if let p = pausedRemaining { return p }
        guard let end = endDate else { return 0 }
        return max(0, end.timeIntervalSince(now))
    }

    func progress(at now: Date = .now) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, remaining(at: now) / total))
    }

    func start(seconds: Int, anchor: UUID) {
        initial = TimeInterval(seconds)
        total = initial
        dismissOver()
        self.anchor = anchor
        pausedRemaining = nil
        endDate = .now.addingTimeInterval(initial)
        scheduleNotification()
        if !askedPermission {
            askedPermission = true
            Task { await self.explainReminders() }
        }
        runLoop()
    }

    // MARK: Permission

    private static let explainedKey = "restRemindersExplained"

    /// Before the first rest that could end in the background: say what the permission is for (S14).
    /// Once ever; after "Not now" only Settings brings it up again.
    private func explainReminders() async {
        guard !UserDefaults.standard.bool(forKey: Self.explainedKey),
              await reminderQuestion() == .explain, isActive else { return }
        UserDefaults.standard.set(true, forKey: Self.explainedKey)
        question = .explain
    }

    /// What there is to ask: nothing when reminders are allowed.
    func reminderQuestion() async -> ReminderQuestion? {
        #if DEBUG
        // -demoRemindersOff: as if notifications were refused (S15), whatever this phone allows.
        if ProcessInfo.processInfo.arguments.contains("-demoRemindersOff") { return .off }
        #endif
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .explain
        case .denied: return .off
        default: return nil
        }
    }

    /// The system's own question. A rest already running gets its reminder.
    func allowReminders() async {
        let ok = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        if ok == true { scheduleNotification() }
    }

    func togglePause() {
        guard isActive else { return }
        if let p = pausedRemaining {
            endDate = .now.addingTimeInterval(p)
            pausedRemaining = nil
            scheduleNotification()
        } else {
            pausedRemaining = remaining()
            endDate = nil
            cancelNotification()
        }
    }

    func adjust(by delta: TimeInterval) {
        guard isActive else { return }
        let new = remaining() + delta
        if new <= 0 { return skip() }
        // Both move, so what has passed stays.
        total = max(new, total + delta)
        if isPaused {
            pausedRemaining = new
        } else {
            endDate = .now.addingTimeInterval(new)
            scheduleNotification()
        }
    }

    /// Another length for the rest that runs: it ends that long after it started.
    func setLength(_ seconds: Int) {
        guard isActive else { return }
        let passed = total - remaining()
        initial = TimeInterval(seconds)
        total = initial
        let left = initial - passed
        if left <= 0 {
            pausedRemaining = nil
            endDate = .now.addingTimeInterval(left)
            complete()
        } else if isPaused {
            pausedRemaining = left
        } else {
            endDate = .now.addingTimeInterval(left)
            scheduleNotification()
        }
    }

    /// From the start again, also one that ran out.
    func restart() {
        if isOver, let a = overAnchor { return start(seconds: Int(initial), anchor: a) }
        guard isActive else { return }
        total = initial
        if isPaused {
            pausedRemaining = initial
        } else {
            endDate = .now.addingTimeInterval(initial)
            scheduleNotification()
        }
    }

    /// A rest as it stands, so undoing what stopped it can bring it back.
    struct Saved: Codable, Equatable {
        fileprivate var anchor: UUID
        fileprivate var total, initial: TimeInterval
        fileprivate var endDate: Date?
        fileprivate var pausedRemaining: TimeInterval?
    }

    /// The running rest, if this set started it.
    func saved(for setID: UUID) -> Saved? { anchor == setID ? saved : nil }

    /// The running rest, for the save file and for undo.
    var saved: Saved? {
        guard let anchor else { return nil }
        return Saved(anchor: anchor, total: total, initial: initial, endDate: endDate, pausedRemaining: pausedRemaining)
    }

    /// Back to its original end time, not while another rest runs. One whose end has passed comes back
    /// as over only when asked (the app was closed while it ran), else not at all.
    func restore(_ s: Saved?, orOver: Bool = false) {
        guard let s, !isActive else { return }
        if s.pausedRemaining == nil, (s.endDate ?? .distantPast) <= .now {
            if orOver, let end = s.endDate {
                (initial, total) = (s.initial, s.total)
                overAnchor = s.anchor
                overSince = end
            }
            return
        }
        anchor = s.anchor
        total = s.total
        initial = s.initial
        endDate = s.endDate
        pausedRemaining = s.pausedRemaining
        dismissOver()
        scheduleNotification()
        runLoop()
    }

    /// No "Rest is over" after a skip. Also ends one still showing: a workout that starts or ends skips.
    func skip() {
        stop()
        dismissOver()
    }

    /// This set is gone or no longer logged: its rest goes, running or over.
    func stopIfAnchored(_ setID: UUID) {
        if anchor == setID { stop() }
        if overAnchor == setID { dismissOver() }
    }

    private func stop() {
        task?.cancel()
        task = nil
        anchor = nil
        endDate = nil
        pausedRemaining = nil
        cancelNotification()
    }

    private func complete() {
        // Only buzz if we are on time; coming back from the background long
        // after the end, the notification already did the job.
        if let end = endDate, Date.now.timeIntervalSince(end) < 2 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            Speech.say("Rest is over")
        }
        finishedAt = endDate ?? .now
        overAnchor = anchor
        overSince = finishedAt
        stop()
    }

    private func runLoop() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if !self.isPaused, self.remaining() <= 0 {
                    self.complete()
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func scheduleNotification() {
        guard let end = endDate else { return }
        let interval = end.timeIntervalSinceNow
        guard interval > 0.5 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        content.body = "Time for your next set."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private func cancelNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Self.reminderIDs)
    }
}
