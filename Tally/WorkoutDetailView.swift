import SwiftUI

/// A finished workout: stats, every set with its records, and actions.
struct WorkoutDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workoutID: UUID
    var backTitle: String

    @State private var confirmDelete = false
    @State private var confirmReplace = false
    @State private var savedTemplate: String?
    @State private var editing: Workout?

    var body: some View {
        Group {
            if let w = store.workout(workoutID) {
                content(w)
            } else {
                VStack(alignment: .leading) {
                    BackLink(title: backTitle)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .dialBackground()
        .toolbar(.hidden, for: .navigationBar)
    }

    private func content(_ w: Workout) -> some View {
        let unit = store.settings.unit
        let prs = store.prSetIDs(w)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackLink(title: backTitle)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                ScreenTitle(text: w.name)
                    .padding(.top, 12)
                    .padding(.horizontal, 24)
                Text(dateLine(w))
                    .font(.text(14))
                    .foregroundStyle(Color.tallyMuted)
                    .padding(.top, 2)
                    .padding(.horizontal, 24)

                HStack(alignment: .top, spacing: 12) {
                    StatBlock(value: "\(Int((w.end ?? w.start).timeIntervalSince(w.start) / 60))", label: "minutes")
                    StatBlock(value: Fmt.grouped(unit.fromKg(store.volumeKg(w))), label: "\(unit.rawValue) lifted")
                    StatBlock(value: "\(prs.count)", label: prs.count == 1 ? "new PR" : "new PRs")
                }
                .padding(.top, 22)
                .padding(.horizontal, 24)
                .padding(.bottom, 4)

                ForEach(w.exercises) { e in
                    exercise(e, prs: prs, unit: unit)
                        .padding(.top, 26)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions(w) }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                dismiss()
                store.deleteWorkout(w.id)
            }
        } message: {
            Text("It will be removed from History and Progress. This can’t be undone.")
        }
        .alert("Replace the workout in progress?", isPresented: $confirmReplace) {
            Button("Replace", role: .destructive) { store.repeatWorkout(w) }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("“\(store.active?.name ?? "")” will be discarded.")
        }
        .alert("Saved as a template", isPresented: Binding(get: { savedTemplate != nil },
                                                           set: { if !$0 { savedTemplate = nil } })) {
            Button("OK") {}
        } message: {
            Text("“\(savedTemplate ?? "")” is now on the Workout tab.")
        }
        .sheet(item: $editing) { WorkoutEditSheet(workout: $0) }
    }

    private func exercise(_ e: ExerciseEntry, prs: Set<UUID>, unit: WeightUnit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(e.name)
                .font(.display(17))
                .tracking(-0.17)
                .foregroundStyle(Color.tallyInk)
                .padding(.horizontal, 24)
            if !e.note.isEmpty {
                Text(e.note)
                    .font(.text(14).italic())
                    .foregroundStyle(Color.tallyMuted)
                    .padding(.top, 2)
                    .padding(.horizontal, 24)
            }
            VStack(spacing: 0) {
                ForEach(Array(e.sets.enumerated()), id: \.element.id) { i, s in
                    if i > 0 { Hairline() }
                    setRow(i + 1, s, type: store.logType(e.name), isPR: prs.contains(s.id), unit: unit)
                }
            }
            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
    }

    private func setRow(_ n: Int, _ s: SetEntry, type: LogType, isPR: Bool, unit: WeightUnit) -> some View {
        HStack(spacing: 10) {
            Text("\(n)")
                .font(.text(14).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .frame(width: 18, alignment: .leading)
            Text(Lift.text(s, type, unit))
                .font(.text(15, .semibold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
            if isPR {
                HStack(spacing: 5) {
                    Circle().fill(Color.tallyAccent).frame(width: 5, height: 5)
                    Text("PR")
                        .font(.text(12, .semibold))
                        .foregroundStyle(Color.tallyInk)
                }
            }
            if let r = s.rpe {
                Text("RPE \(Fmt.number(r))")
                    .font(.text(13).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
            }
            Spacer(minLength: 4)
            let max = Lift.e1RM(s)
            if max > 0, type == .weightReps {
                Text("est. max \(Fmt.number(unit.fromKg(max).rounded()))")
                    .font(.text(13).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private func dateLine(_ w: Workout) -> String {
        let day = w.start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let time = w.start.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(time)"
    }

    private func actions(_ w: Workout) -> some View {
        VStack(spacing: 0) {
            BigButton(title: "Repeat this workout") {
                if store.active != nil { confirmReplace = true } else { store.repeatWorkout(w) }
            }
            HStack(spacing: 0) {
                QuietButton(title: "Save as template") { savedTemplate = store.saveTemplate(from: w).name }
                QuietButton(title: "Edit") { editing = w }
                QuietButton(title: "Delete") { confirmDelete = true }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .background { BottomFade() }
    }
}

/// Fades the scrolling content out under a pinned bottom block.
private struct BottomFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Dial.bgBottom.opacity(0), location: 0),
                               .init(color: Dial.bgBottom, location: 0.3)],
                       startPoint: .top, endPoint: .bottom)
            .padding(.top, -24)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }
}

/// Edit a finished workout: its name, and the values of each set.
struct WorkoutEditSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Workout
    @State private var text: [UUID: [FieldKind: String]] = [:]

    init(workout: Workout) {
        _draft = State(initialValue: workout)
    }

    var body: some View {
        let unit = store.settings.unit
        VStack(spacing: 0) {
            HStack {
                RaisedButton(title: "Cancel") { dismiss() }
                Spacer()
            }
            .frame(height: 44)
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "Edit workout")
                        .padding(.top, 8)
                        .padding(.horizontal, 24)
                    SectionLabel(text: "Name")
                        .padding(.horizontal, 24)
                        .padding(.top, 18)
                        .padding(.bottom, 8)
                    TextField("Name", text: $draft.name)
                        .font(.display(19))
                        .foregroundStyle(Color.tallyInk)
                        .padding(.horizontal, 20)
                        .frame(height: 56)
                        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .padding(.horizontal, 16)

                    ForEach(draft.exercises) { e in
                        let type = store.logType(e.name)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.name)
                                .font(.display(17))
                                .tracking(-0.17)
                                .foregroundStyle(Color.tallyInk)
                                .padding(.horizontal, 24)
                                .padding(.top, 26)
                                .padding(.bottom, 10)
                            VStack(spacing: 0) {
                                HStack {
                                    Text("SET").frame(width: 34, alignment: .leading)
                                    ForEach(type.fields, id: \.self) { k in
                                        Text(header(k, type, unit)).frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.leading, 12)
                                    }
                                    Color.clear.frame(width: 32)
                                }
                                .font(.text(12, .semibold))
                                .tracking(1)
                                .foregroundStyle(Color.tallyMuted)
                                .frame(height: 36)
                                .padding(.horizontal, 16)
                                ForEach(Array(e.sets.enumerated()), id: \.element.id) { i, s in
                                    Hairline()
                                    editRow(i + 1, exID: e.id, set: s, fields: type.fields, canRemove: e.sets.count > 1)
                                        .padding(.horizontal, 16)
                                }
                            }
                            .padding(.top, 4)
                            .raised(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BigButton(title: "Save changes", enabled: !draft.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                save(unit)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background { BottomFade() }
        }
        .dialBackground()
        .presentationBackground { DialBackground() }
        .onAppear {
            for e in draft.exercises {
                for s in e.sets {
                    text[s.id] = [
                        .weight: s.weightKg.map { Fmt.number(unit.fromKg($0)) } ?? "",
                        .reps: s.reps.map(String.init) ?? "",
                        .seconds: s.seconds.map { Fmt.clock(Double($0)) } ?? "",
                        .distance: s.distanceM.map { Fmt.number(unit.fromMetres($0)) } ?? "",
                    ]
                }
            }
        }
    }

    private func header(_ k: FieldKind, _ type: LogType, _ unit: WeightUnit) -> String {
        switch k {
        case .weight: type.weightLabel(unit).uppercased()
        case .reps: "REPS"
        case .seconds: "TIME"
        case .distance: unit.distanceLabel.uppercased()
        }
    }

    private func editRow(_ n: Int, exID: UUID, set s: SetEntry, fields: [FieldKind], canRemove: Bool) -> some View {
        HStack {
            Text("\(n)")
                .font(.text(14).monospacedDigit())
                .foregroundStyle(Color.tallyMuted)
                .frame(width: 34, alignment: .leading)
            ForEach(fields, id: \.self) { k in
                field(Binding(get: { text[s.id]?[k] ?? "" }, set: { text[s.id, default: [:]][k] = $0 }),
                      placeholder: k == .seconds ? "0:00" : "–",
                      keyboard: k == .reps ? .numberPad : (k == .seconds ? .numbersAndPunctuation : .decimalPad))
            }
            Button {
                withAnimation {
                    if let i = draft.exercises.firstIndex(where: { $0.id == exID }) {
                        draft.exercises[i].sets.removeAll { $0.id == s.id }
                    }
                }
            } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(canRemove ? Color.tallyMuted : Color.tallyTickMinor)
                    .frame(width: 32, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(!canRemove)
            .accessibilityLabel("Remove set \(n)")
        }
        .frame(height: 56)
    }

    private func field(_ value: Binding<String>, placeholder: String, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: value)
            .keyboardType(keyboard)
            .font(.text(15, .semibold).monospacedDigit())
            .foregroundStyle(Color.tallyInk)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .well(Capsule())
            .frame(maxWidth: .infinity)
    }

    /// "1:30" or "90" -> 90 seconds.
    private func parseSeconds(_ t: String) -> Int? {
        let parts = t.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2, let m = parts[0], let s = parts[1] { return m * 60 + s }
        if parts.count == 1, let s = parts[0] { return s }
        return nil
    }

    private func save(_ unit: WeightUnit) {
        var w = draft
        w.name = w.name.trimmingCharacters(in: .whitespaces)
        for i in w.exercises.indices {
            let type = store.logType(w.exercises[i].name)
            for j in w.exercises[i].sets.indices {
                let id = w.exercises[i].sets[j].id
                guard let t = text[id] else { continue }
                func num(_ k: FieldKind) -> Double? { t[k].flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } }
                if type.fields.contains(.weight) { w.exercises[i].sets[j].weightKg = num(.weight).map(unit.toKg) }
                if type.fields.contains(.reps) { w.exercises[i].sets[j].reps = t[.reps].flatMap { Int($0) } }
                if type.fields.contains(.seconds) { w.exercises[i].sets[j].seconds = t[.seconds].flatMap(parseSeconds) }
                if type.fields.contains(.distance) { w.exercises[i].sets[j].distanceM = num(.distance).map(unit.toMetres) }
            }
            // A set with nothing in its last field (reps or time) is dropped.
            w.exercises[i].sets.removeAll { s in
                switch type.fields.last! {
                case .reps: (s.reps ?? 0) == 0
                case .seconds: (s.seconds ?? 0) == 0
                default: false
                }
            }
        }
        w.exercises.removeAll { $0.sets.isEmpty }
        store.updateFinished(w)
        dismiss()
    }
}
