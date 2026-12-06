import SwiftUI

// MARK: - Finish summary

struct SummarySheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var confirmDiscard = false

    var body: some View {
        let unit = store.settings.unit
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.tallyTick)
                        Text("Saved")
                            .font(.text(14))
                            .foregroundStyle(Color.tallyMuted)
                    }
                    .padding(.horizontal, 24)
                    ScreenTitle(text: workout.name)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)

                    HStack(spacing: 12) {
                        StatBlock(value: Fmt.duration((workout.end ?? .now).timeIntervalSince(workout.start)), label: "Duration")
                        StatBlock(value: "\(workout.doneSetCount)", label: "Sets")
                        StatBlock(value: "\(Fmt.grouped(unit.fromKg(store.volumeKg(workout))))", label: "Volume, \(unit.rawValue)")
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 18)
                    .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 20)

                    if !workout.exercises.isEmpty {
                        SectionLabel(text: "Exercises")
                            .padding(.horizontal, 24)
                            .padding(.top, 26)
                            .padding(.bottom, 10)
                        VStack(spacing: 0) {
                            ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { i, ex in
                                if i > 0 { Hairline() }
                                HStack {
                                    Text(ex.name)
                                        .font(.text(15, .semibold))
                                        .foregroundStyle(Color.tallyInk)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text("\(ex.sets.filter(\.done).count) sets")
                                        .font(.text(14))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.tallyMuted)
                                }
                                .padding(.horizontal, 20)
                                .frame(minHeight: 52)
                            }
                        }
                        .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 4) {
                BigButton(title: "Done") { dismiss() }
                QuietButton(title: "Discard workout") { confirmDiscard = true }
                    .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                        Button("Discard workout", role: .destructive) {
                            store.discardFinished(workout.id)
                            dismiss()
                        }
                    } message: {
                        Text("It will be removed and can't be recovered.")
                    }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .dialBackground()
        .presentationBackground { DialBackground() }
        .presentationDetents([.medium, .large])
    }
}
