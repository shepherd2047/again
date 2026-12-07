import SwiftUI
import UserNotifications

/// Rest countdown anchored to the set that started it. Based on an end date,
/// so it stays correct while the app is in the background.
@Observable @MainActor
final class RestTimer {
    private(set) var anchor: UUID?
    private(set) var total: TimeInterval = 90
    private(set) var endDate: Date?
    private(set) var pausedRemaining: TimeInterval?
    /// When the last rest ran out on its own (not skipped). The workout bar on the other
    /// tabs uses it to say "Rest over" for a while.
    private(set) var finishedAt: Date?

    @ObservationIgnored private var initial: TimeInterval = 90
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Set by DEBUG screenshot runs so the permission alert does not cover the screen.
    @ObservationIgnored var askedPermission = false

    private static let notificationID = "tally.rest"

    var isActive: Bool { anchor != nil }
    var isPaused: Bool { pausedRemaining != nil }

    /// True for a minute after a rest ran out on its own, until the next rest starts.
    func finishedRecently(at now: Date = .now) -> Bool {
        guard !isActive, let f = finishedAt else { return false }
        return now.timeIntervalSince(f) < 60
    }

    /// Clears "Rest over" once the user is back on the workout.
    func acknowledgeFinish() { finishedAt = nil }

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
        finishedAt = nil
        self.anchor = anchor
        pausedRemaining = nil
        endDate = .now.addingTimeInterval(initial)
        if askedPermission {
            scheduleNotification()
        } else {
            askedPermission = true
            Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                self.scheduleNotification()
            }
        }
        runLoop()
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
        total = max(total, new)
        if isPaused {
            pausedRemaining = new
        } else {
            endDate = .now.addingTimeInterval(new)
            scheduleNotification()
        }
    }

    func reset() {
        guard isActive else { return }
        total = initial
        if isPaused {
            pausedRemaining = initial
        } else {
            endDate = .now.addingTimeInterval(initial)
            scheduleNotification()
        }
    }

    func skip() { stop() }

    func stopIfAnchored(_ setID: UUID) {
        if anchor == setID { stop() }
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
        }
        finishedAt = endDate ?? .now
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
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }
}
