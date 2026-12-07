import SwiftUI

/// What a template will start: its exercises with last time's top set, then Edit and Start.
/// Opened by tapping a template row (or the Up next dock) on Start.
struct TemplatePreview: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let template: Template
    /// A saved template shows Edit; a one-off (the last workout) shows Save.
    var isSaved = true
    let onStart: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel(text: isSaved ? "Template" : "Last workout")
                        .padding(.horizontal, 24)
                    Text(template.name)
                        .font(.display(34, .bold))
                        .tracking(-1.2)
                        .foregroundStyle(Color.tallyInk)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                    Text(summaryLine)
                        .font(.text(14))
                        .foregroundStyle(Color.tallyMuted)
                        .monospacedDigit()
                        .padding(.horizontal, 24)
                        .padding(.top, 4)

                    exerciseList
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                }
                .padding(.top, 26)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 10) {
                Button(action: onEdit) {
                    Text(isSaved ? "Edit" : "Save")
                        .font(.text(15, .semibold))
                        .foregroundStyle(Color.tallyInk)
                        .frame(width: 96, height: 62)
                        .raised(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(isSaved ? "Edit \(template.name)" : "Save \(template.name) as a template")
                BigButton(title: "Start \(template.name)", action: onStart)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .presentationDragIndicator(.visible)
        .presentationBackground { DialBackground() }
    }

    private var exerciseList: some View {
        VStack(spacing: 0) {
            ForEach(Array(template.items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Hairline() }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName)
                            .font(.text(15, .semibold))
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                        Text(lastLine(item.exerciseName))
                            .font(.text(13))
                            .foregroundStyle(Color.tallyMuted)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(item.sets == 1 ? "1 set" : "\(item.sets) sets")
                        .font(.text(14))
                        .foregroundStyle(Color.tallyMuted)
                        .monospacedDigit()
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 56)
                .accessibilityElement(children: .combine)
            }
            if template.items.isEmpty {
                Text("No exercises yet")
                    .font(.text(15))
                    .foregroundStyle(Color.tallyMuted)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
        }
        .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func lastLine(_ name: String) -> String {
        guard let s = store.lastTopSet(for: name) else { return "New to you" }
        return "last " + Lift.text(s, store.logType(name), store.settings.unit)
    }

    private var totalSets: Int { template.items.reduce(0) { $0 + $1.sets } }

    /// Average length of earlier workouts with this name, else about 3 minutes a set.
    private var minutes: Int {
        let past = store.finished.filter { $0.name.caseInsensitiveCompare(template.name) == .orderedSame && $0.end != nil }
        if !past.isEmpty {
            let avg = past.reduce(0.0) { $0 + ($1.end!.timeIntervalSince($1.start)) } / Double(past.count)
            return max(5, Int((avg / 60 / 5).rounded()) * 5)
        }
        return max(5, Int((Double(totalSets * 3) / 5).rounded()) * 5)
    }

    private var summaryLine: String {
        let n = template.items.count
        var parts = [n == 1 ? "1 exercise" : "\(n) exercises",
                     totalSets == 1 ? "1 set" : "\(totalSets) sets"]
        if n > 0 { parts.append("about \(minutes) min") }
        if let d = store.lastDoneByName[template.name.lowercased()] { parts.append("last done " + Self.when(d)) }
        return parts.joined(separator: " · ")
    }

    /// "today", "yesterday", "Wednesday" within the week, else "12 days ago".
    static func when(_ d: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        switch n {
        case ..<1: return "today"
        case 1: return "yesterday"
        case 2..<7: return d.formatted(.dateTime.weekday(.wide))
        default: return "\(n) days ago"
        }
    }
}
