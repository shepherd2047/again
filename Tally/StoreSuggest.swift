import Foundation

/// What the Start screen's "Up next" dock offers.
struct UpNext: Equatable {
    /// A saved template, or (when no template is in use) the last workout as a one-off template.
    var template: Template
    /// True when `template` is one of `store.templates` (so it can be edited and is left out of the list).
    var isSaved: Bool
    var lastDone: Date?
}

extension Store {
    /// Most recent finished workout per lowercased name.
    var lastDoneByName: [String: Date] {
        var d: [String: Date] = [:]
        for w in finished {
            let k = w.name.lowercased()
            if d[k].map({ w.start > $0 }) ?? true { d[k] = w.start }
        }
        return d
    }

    /// The template that's due: among templates done in the last 4 weeks, the one done longest ago.
    /// nil when no template was used in that window.
    func upNextTemplate(now: Date = .now) -> Template? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: now) ?? now
        let last = lastDoneByName
        return templates
            .compactMap { t -> (Template, Date)? in
                guard !t.items.isEmpty, let d = last[t.name.lowercased()], d >= cutoff else { return nil }
                return (t, d)
            }
            .min { $0.1 < $1.1 }?.0
    }

    /// The dock's suggestion: the due template, else the last workout, else nothing.
    func upNext(now: Date = .now) -> UpNext? {
        let last = lastDoneByName
        if let t = upNextTemplate(now: now) {
            return UpNext(template: t, isSaved: true, lastDone: last[t.name.lowercased()])
        }
        guard let w = historyNewestFirst.first, !w.exercises.isEmpty else { return nil }
        let t = Template(name: w.name, items: w.exercises.map { TemplateItem(exerciseName: $0.name, sets: max(1, $0.sets.count)) })
        return UpNext(template: t, isSaved: false, lastDone: w.start)
    }

    /// The best done set of this exercise in the most recent finished workout that has it
    /// (heaviest, then most reps), for "last 80 kg × 6".
    func lastTopSet(for name: String) -> SetEntry? {
        for w in historyNewestFirst {
            guard let e = w.exercises.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { continue }
            let done = e.sets.filter(\.done)
            guard !done.isEmpty else { continue }
            return done.max { a, b in
                let wa = a.weightKg ?? 0, wb = b.weightKg ?? 0
                if wa != wb { return wa < wb }
                return (a.reps ?? a.seconds ?? 0) < (b.reps ?? b.seconds ?? 0)
            }
        }
        return nil
    }
}

/// "Today", "Yesterday", "4 days ago".
enum RelativeDay {
    static func text(_ d: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        switch n {
        case ..<1: return "Today"
        case 1: return "Yesterday"
        default: return "\(n) days ago"
        }
    }
}
