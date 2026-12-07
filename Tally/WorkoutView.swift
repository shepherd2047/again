import SwiftUI

/// The live workout screen, "Dial" layout: one set at a time, weight on a ruler, reps on a picker.
struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var showAddExercise = false
    @State private var pickerPreselected: [String] = []
    @State private var showDiscard = false
    @State private var showRename = false
    @State private var showNote = false
    @State private var draft = ""
    private static let rpeValues: [Double] = Array(stride(from: 10.0, through: 6.0, by: -0.5))

    var body: some View {
        let w = store.active ?? Workout(name: "", start: .now)
        let ex = currentExercise(w)
        VStack(spacing: 0) {
            header(w)
                .padding(.horizontal, 24)
                .padding(.top, 4)
            tabs(w, selected: ex?.id)
                .padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let ex {
                        Text(ex.name)
                            .font(.display(44, .bold))
                            .tracking(-44 * 0.035)
                            .foregroundStyle(Color.tallyInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 24)
                            .padding(.top, 4)
                            .accessibilityAddTraits(.isHeader)
                        chips(ex)
                        if store.rest.isActive { newBestLine(ex) }
                        if !ex.note.isEmpty {
                            Text(ex.note)
                                .font(.text(14))
                                .foregroundStyle(Color.tallyMuted)
                                .padding(.horizontal, 24)
                                .padding(.top, 10)
                        }
                        Group {
                            if store.rest.isActive {
                                RestPanel()
                            } else if let idx = heroIndex(ex) {
                                hero(ex, index: idx)
                            } else {
                                allDone(ex, in: w)
                            }
                        }
                        .padding(.top, 14)
                        .transition(.opacity)
                    } else {
                        emptyState.padding(.horizontal, 24)
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 16)
                .animation(.easeInOut(duration: 0.25), value: store.rest.isActive)
            }
            .scrollIndicators(.hidden)
        }
        .dialBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.pad.focus != nil {
                NumberPad().transition(.move(edge: .bottom))
            } else {
                bottomBar(ex, in: w)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
            }
        }
        .animation(.snappy(duration: 0.25), value: store.pad.focus != nil)
        .sheet(isPresented: $showAddExercise) { ExercisePicker(preselected: pickerPreselected) { store.addExercises($0) } }
        .confirmationDialog("Discard this workout?", isPresented: $showDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { store.discard() }
        } message: {
            Text("Everything logged in this workout will be lost.")
        }
        .alert("Rename workout", isPresented: $showRename) {
            TextField("Workout name", text: $draft)
            Button("Save") {
                let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.active?.name = name }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Note", isPresented: $showNote) {
            TextField("e.g. belt on the top set", text: $draft)
            Button("Save") {
                if let id = ex?.id {
                    let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.updateExercise(id) { $0.note = note }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        #if DEBUG
        .task { demoSetup() }
        #endif
    }

    // MARK: Selection

    private func currentExercise(_ w: Workout) -> ExerciseEntry? {
        if let id = store.selectedExerciseID, let e = w.exercises.first(where: { $0.id == id }) { return e }
        return w.exercises.first { $0.sets.contains { !$0.done } } ?? w.exercises.first
    }

    /// The set the hero shows: the undone set the pad is on, else the first undone set.
    private func heroIndex(_ ex: ExerciseEntry) -> Int? {
        if let f = store.pad.focus, f.exID == ex.id,
           let i = ex.sets.firstIndex(where: { $0.id == f.setID }), !ex.sets[i].done {
            return i
        }
        return ex.sets.firstIndex { !$0.done }
    }

    private func select(_ id: UUID) {
        store.padDone()
        withAnimation(.easeInOut(duration: 0.2)) { store.selectedExerciseID = id }
    }

    // MARK: Header and exercise tabs

    private func header(_ w: Workout) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                draft = w.name
                showRename = true
            } label: {
                Text(w.name)
                    .font(.display(17))
                    .foregroundStyle(Color.tallyInk)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { draft = w.name; showRename = true } label: { Label("Rename", systemImage: "pencil") }
                Button(role: .destructive) { showDiscard = true } label: { Label("Discard workout", systemImage: "trash") }
            }
            .accessibilityHint("Rename. Touch and hold for more options.")

            TimelineView(.periodic(from: w.start, by: 1)) { ctx in
                Text(Fmt.elapsed(ctx.date.timeIntervalSince(w.start)))
                    .font(.text(15).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
            }
            .accessibilityLabel("Elapsed time")

            Spacer()

            RaisedButton(title: "Finish") { store.finish() }
        }
        .frame(height: 44)
    }

    private func tabs(_ w: Workout, selected: UUID?) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 22) {
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                        let isSel = e.id == selected
                        Button { select(e.id) } label: {
                            HStack(spacing: 7) {
                                if isSel { Circle().fill(Color.tallyAccent).frame(width: 6, height: 6) }
                                Text(e.name)
                                    .font(.text(15, isSel ? .semibold : .medium))
                                    .foregroundStyle(isSel ? Color.tallyInk : Color.tallyMuted)
                                    .lineLimit(1)
                            }
                            .frame(height: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { withAnimation { store.moveUp(e.id) } } label: {
                                Label("Move left", systemImage: "arrow.left")
                            }
                            .disabled(i == 0)
                            Button(role: .destructive) { withAnimation { store.removeExercise(e.id) } } label: {
                                Label("Remove exercise", systemImage: "trash")
                            }
                        }
                        .id(e.id)
                        .accessibilityAddTraits(isSel ? .isSelected : [])
                    }
                    Button { store.padDone(); showAddExercise = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add exercise")
                }
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selected) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    // MARK: Set chips

    private func chips(_ ex: ExerciseEntry) -> some View {
        let current = heroIndex(ex)
        let unit = store.settings.unit
        let type = store.logType(ex.name)
        let prs = records(ex).ids
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                    if s.done {
                        Button {
                            store.padDone()
                            withAnimation(.easeInOut(duration: 0.2)) { store.unlog(ex.id, s.id) }
                        } label: {
                            HStack(spacing: 7) {
                                if prs.contains(s.id) {
                                    Text("PR")
                                        .font(.text(12, .bold))
                                        .tracking(0.5)
                                        .foregroundStyle(Color.tallyAccent)
                                } else {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color.tallyTick)
                                }
                                Text(Lift.text(s, type, unit, compact: true).replacingOccurrences(of: "×", with: " × "))
                                    .font(.text(15, .semibold).monospacedDigit())
                                    .foregroundStyle(Color.tallyInk)
                            }
                            .padding(.leading, 12)
                            .padding(.trailing, 14)
                            .frame(height: 38)
                            .raised(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Set \(i + 1), \(Lift.text(s, type, unit))\(prs.contains(s.id) ? ", record" : "")")
                        .accessibilityHint("Un-logs this set so you can edit it")
                    } else if i == current && !store.rest.isActive {
                        Text("Set \(i + 1)")
                            .font(.text(15, .semibold))
                            .foregroundStyle(Color.tallyInk)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .overlay(Capsule().strokeBorder(Color.tallyAccent, lineWidth: 1.5))
                    } else {
                        Text("Set \(i + 1)")
                            .font(.text(15, .medium))
                            .foregroundStyle(Color.tallyMuted)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .well(Capsule())
                    }
                }
                Button { store.addSet(ex.id) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.tallyMuted)
                        .frame(width: 38, height: 38)
                        .raised(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Add a set")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .animation(.easeInOut(duration: 0.2), value: ex.sets.map(\.done))
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Hero

    @ViewBuilder
    private func hero(_ ex: ExerciseEntry, index: Int) -> some View {
        let s = ex.sets[index]
        let sug = store.suggestion(ex.id, index: index)
        let unit = store.settings.unit
        let type = store.logType(ex.name)
        let last = store.lastSets(for: ex.name)
        let lastSet = index < last.count ? last[index] : nil
        let fields = type.fields
        let key = "\(ex.id)-\(s.id)"
        VStack(alignment: .leading, spacing: 0) {
            if fields.contains(.weight) {
                let kg = s.weightKg ?? sug.weightKg
                let barbell = type == .weightReps && store.info(ex.name)?.equipment == .barbell
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 10) {
                        numeral(FieldRef(exID: ex.id, setID: s.id, kind: .weight),
                                value: Fmt.number(unit.fromKg(kg ?? 0)), unit: type.weightLabel(unit),
                                size: 124, inset: 0, expand: false)
                        lastLine(lastSet, type: type, unit: unit, currentKg: kg)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if barbell {
                        BarbellPlates(totalKg: kg ?? 0, unit: unit)
                    }
                }
                .padding(.leading, 24)
                .padding(.trailing, 12)
                WeightRuler(valueKg: kg ?? 0, lastKg: lastSet?.done == true ? lastSet?.weightKg : nil, unit: unit) { v in
                    store.updateSet(ex.id, s.id) { $0.weightKg = v }
                }
                .id(key)
                .padding(.horizontal, 16)
                .padding(.top, 20)
            } else if fields == [.reps] {
                numeral(FieldRef(exID: ex.id, setID: s.id, kind: .reps),
                        value: (s.reps ?? sug.reps).map(String.init) ?? "0", unit: "reps")
                lastLine(lastSet, type: type, unit: unit, currentKg: nil)
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(fields, id: \.self) { k in
                        otherField(ex.id, s, sug, k, unit: unit)
                    }
                }
                .padding(.horizontal, 24)
                lastLine(lastSet, type: type, unit: unit, currentKg: nil)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
            }
            if fields.contains(.reps) {
                HStack(spacing: 0) {
                    SectionLabel(text: "Reps")
                    noteAndRPE(ex, setID: s.id)
                }
                .frame(height: 36)
                .padding(.leading, 24)
                .padding(.trailing, 24)
                .padding(.top, 14)
                RepsPicker(value: s.reps ?? sug.reps ?? 8) { r in
                    store.updateSet(ex.id, s.id) { $0.reps = r }
                }
                .id(key)
                .padding(.horizontal, 16)
            } else {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    noteAndRPE(ex, setID: s.id)
                }
                .frame(height: 36)
                .padding(.horizontal, 24)
                .padding(.top, 14)
            }
        }
    }

    /// Under the hero: "↑ 2.5 kg more than last time" when the weight beats last time,
    /// otherwise "Last time 92.5 × 8". Nothing when there is no last time.
    @ViewBuilder
    private func lastLine(_ last: SetEntry?, type: LogType, unit: WeightUnit, currentKg: Double?) -> some View {
        if let l = last, l.done {
            let diff = (currentKg.map(unit.fromKg) ?? 0) - (l.weightKg.map(unit.fromKg) ?? 0)
            if type == .weightReps || type == .weightedBodyweight, currentKg != nil, l.weightKg != nil, diff > 0.001 {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.tallyAccent)
                    Text("\(Fmt.number(diff)) \(unit.rawValue)")
                        .font(.text(14, .semibold).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                    Text("more than last time")
                        .font(.text(14, .medium))
                        .foregroundStyle(Color.tallyMuted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityElement(children: .combine)
            } else {
                Text("Last time \(Lift.text(l, type, unit, compact: true).replacingOccurrences(of: "×", with: " × "))")
                    .font(.text(14, .medium).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    /// The hero numeral with its unit on the baseline. Tap to type.
    private func numeral(_ ref: FieldRef, value: String, unit: String, size: CGFloat = 112,
                         inset: CGFloat = 24, expand: Bool = true) -> some View {
        let isActive = store.pad.focus == ref
        let typed = ref.kind == .seconds ? Int(store.pad.text).map { Fmt.clock(Double(($0 / 100) * 60 + $0 % 100)) } ?? "" : store.pad.text
        let shown = isActive ? (typed.isEmpty ? value : typed) : value
        return Button { store.focusField(ref) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(shown)
                    .font(.display(size, .bold).monospacedDigit())
                    .tracking(-size * 0.05)
                    .foregroundStyle(isActive && store.pad.text.isEmpty ? AnyShapeStyle(Color.tallyMuted) : AnyShapeStyle(Dial.heroFill))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.vertical, size > 100 ? -size * 0.12 : 0)
                Text(unit)
                    .font(.text(size > 60 ? 18 : 15, .semibold))
                    .foregroundStyle(Color.tallyMuted)
                    .layoutPriority(1)
                if expand { Spacer(minLength: 0) }
            }
            .padding(.horizontal, inset)
            .overlay(alignment: .bottomLeading) {
                Capsule().fill(Color.tallyAccent).frame(width: 44, height: 3)
                    .padding(.leading, inset)
                    .opacity(isActive ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(unit), \(shown)")
        .accessibilityHint("Opens the number pad")
    }

    private func otherField(_ exID: UUID, _ s: SetEntry, _ sug: SetEntry, _ k: FieldKind, unit: WeightUnit) -> some View {
        let ref = FieldRef(exID: exID, setID: s.id, kind: k)
        let (value, label, step): (String, String, String) = switch k {
        case .seconds: ((s.seconds ?? sug.seconds).map { Fmt.clock(Double($0)) } ?? "0:00", "time", "15 s")
        case .distance: ((s.distanceM ?? sug.distanceM).map { Fmt.number(unit.fromMetres($0)) } ?? "0", unit.distanceLabel, "0.1")
        case .reps: ((s.reps ?? sug.reps).map(String.init) ?? "0", "reps", "1")
        case .weight: ((s.weightKg ?? sug.weightKg).map { Fmt.number(unit.fromKg($0)) } ?? "0", unit.rawValue, Fmt.number(unit.step))
        }
        return VStack(alignment: .leading, spacing: 12) {
            numeral(ref, value: value, unit: label, size: 64)
                .padding(.horizontal, -24)
            HStack(spacing: 8) {
                stepButton("minus", "Decrease \(label)") { store.padDone(); store.stepValue(exID, s.id, k, -1) }
                Text(step).font(.text(12, .semibold)).foregroundStyle(Color.tallyMuted)
                stepButton("plus", "Increase \(label)") { store.padDone(); store.stepValue(exID, s.id, k, 1) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepButton(_ symbol: String, _ a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.tallyInk)
                .frame(width: 48, height: 48)
                .raised(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(a11y)
    }

    private func allDone(_ ex: ExerciseEntry, in w: Workout) -> some View {
        let next = nextExercise(after: ex, in: w)
        return VStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.tallyTick)
                .frame(width: 64, height: 64)
                .well(Circle())
            Text(ex.sets.isEmpty ? "No sets planned" : "All sets done")
                .font(.display(24))
                .foregroundStyle(Color.tallyInk)
            Text(next.map { "Up next: \($0.name)" } ?? "Add a set, or finish when you are ready.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add your first exercise")
                .font(.display(34))
                .tracking(-1)
                .foregroundStyle(Color.tallyInk)
            Text("Pick a lift and Again will show one set at a time.")
                .font(.text(15))
                .foregroundStyle(Color.tallyMuted)
        }
        .padding(.top, 20)
    }

    private func nextExercise(after ex: ExerciseEntry, in w: Workout) -> ExerciseEntry? {
        guard let i = w.exercises.firstIndex(where: { $0.id == ex.id }), i + 1 < w.exercises.count else { return nil }
        return w.exercises[i + 1]
    }

    // MARK: Records

    /// Sets logged in this workout that beat every earlier set of the exercise (history first,
    /// then earlier sets today), with the set each one beat. No records without any history.
    private func records(_ ex: ExerciseEntry) -> (ids: Set<UUID>, beaten: [UUID: SetEntry]) {
        let type = store.logType(ex.name)
        var best: (score: Double, set: SetEntry)?
        for session in store.sessions(ex.name) {
            for s in session.sets {
                if let v = Lift.score(s, type), v > (best?.score ?? -Double.infinity) { best = (v, s) }
            }
        }
        guard var b = best else { return ([], [:]) }
        var ids = Set<UUID>()
        var beaten: [UUID: SetEntry] = [:]
        for s in ex.sets where s.done {
            guard let v = Lift.score(s, type), v > b.score + 0.0001 else { continue }
            ids.insert(s.id)
            beaten[s.id] = b.set
            b = (v, s)
        }
        return (ids, beaten)
    }

    /// During rest after a record: "↑ New best  95 × 8 beats 92.5 × 8". No banner.
    @ViewBuilder
    private func newBestLine(_ ex: ExerciseEntry) -> some View {
        let rec = records(ex)
        if let anchor = store.rest.anchor, rec.ids.contains(anchor),
           let set = ex.sets.first(where: { $0.id == anchor }), let old = rec.beaten[anchor] {
            let type = store.logType(ex.name)
            let unit = store.settings.unit
            let now = Lift.text(set, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ")
            let before = Lift.text(old, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ")
            HStack(spacing: 8) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.tallyAccent)
                Text("New best")
                    .font(.text(15, .semibold))
                    .foregroundStyle(Color.tallyInk)
                Text("\(now) beats \(before)")
                    .font(.text(15, .medium).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Bottom block

    @ViewBuilder
    private func bottomBar(_ ex: ExerciseEntry?, in w: Workout) -> some View {
        VStack(spacing: 10) {
            if let ex {
                if store.rest.isActive {
                    restBottom(ex, in: w)
                } else if let idx = heroIndex(ex) {
                    BigButton(title: "Log set \(idx + 1)") {
                        if store.logCurrentSet(ex.id) {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                    }
                } else {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        noteAndRPE(ex, setID: nil)
                    }
                    .frame(height: 36)
                    .padding(.horizontal, 8)
                    if let next = nextExercise(after: ex, in: w) {
                        BigButton(title: "Next: \(next.name)") { select(next.id) }
                    } else {
                        BigButton(title: "Add a set") { store.addSet(ex.id) }
                    }
                }
            } else {
                BigButton(title: "Add exercise") { showAddExercise = true }
            }
        }
    }

    /// "Note" and "RPE" text buttons; they sit on the right of the REPS label row.
    private func noteAndRPE(_ ex: ExerciseEntry, setID currentID: UUID?) -> some View {
        let currentRPE = currentID.flatMap { store.set(ex.id, $0)?.rpe }
        return HStack(spacing: 16) {
            Button(ex.note.isEmpty ? "Note" : "Edit note") {
                draft = ex.note
                showNote = true
            }
            .buttonStyle(.plain)
            .frame(height: 44)
            .contentShape(Rectangle())
            Menu {
                ForEach(Self.rpeValues, id: \.self) { v in
                    Button {
                        if let id = currentID { store.updateSet(ex.id, id) { $0.rpe = v } }
                    } label: {
                        if currentRPE == v { Label("RPE \(Fmt.number(v))", systemImage: "checkmark") }
                        else { Text("RPE \(Fmt.number(v))") }
                    }
                }
                if currentRPE != nil {
                    Divider()
                    Button("Clear RPE", role: .destructive) {
                        if let id = currentID { store.updateSet(ex.id, id) { $0.rpe = nil } }
                    }
                }
            } label: {
                Text(currentRPE.map { "RPE \(Fmt.number($0))" } ?? "RPE")
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(currentID == nil)
            .opacity(currentID == nil ? 0.4 : 1)
        }
        .font(.text(14, .medium))
        .foregroundStyle(Color.tallyMuted)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder
    private func restBottom(_ ex: ExerciseEntry, in w: Workout) -> some View {
        let unit = store.settings.unit
        let upNext: String = {
            if let i = ex.sets.firstIndex(where: { !$0.done }) {
                let sug = store.suggestion(ex.id, index: i)
                var s = ex.sets[i]
                if s.weightKg == nil { s.weightKg = sug.weightKg }
                if s.reps == nil { s.reps = sug.reps }
                if s.seconds == nil { s.seconds = sug.seconds }
                if s.distanceM == nil { s.distanceM = sug.distanceM }
                let type = store.logType(ex.name)
                let hasValue = s.reps != nil || s.seconds != nil || s.distanceM != nil
                let value = Lift.text(s, type, unit, compact: true).replacingOccurrences(of: "×", with: " × ")
                if hasValue { return "Set \(i + 1) · \(value)" }
                return "Set \(i + 1)"
            }
            if let next = nextExercise(after: ex, in: w) { return next.name }
            return ""
        }()
        let anchor = store.rest.anchor
        let anchorEx = w.exercises.first { e in e.sets.contains { $0.id == anchor } }
        let anchorIndex = anchorEx?.sets.firstIndex { $0.id == anchor }

        HStack {
            Group {
                if upNext.isEmpty {
                    Text("Last set of the workout logged").foregroundStyle(Color.tallyMuted)
                } else {
                    Text("Up next  ").foregroundStyle(Color.tallyMuted)
                        + Text(upNext).font(.text(14, .semibold).monospacedDigit()).foregroundStyle(Color.tallyInk)
                }
            }
            .font(.text(14))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            if let anchorEx, let anchorIndex, let anchor {
                Button("Edit set \(anchorIndex + 1)") {
                    store.focusField(FieldRef(exID: anchorEx.id, setID: anchor,
                                              kind: store.logType(anchorEx.name).fields[0]))
                }
                .font(.text(14, .medium))
                .foregroundStyle(Color.tallyMuted)
                .buttonStyle(.plain)
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 8)
        BigButton(title: "Skip rest", fill: .ink) { store.rest.skip() }
    }

    #if DEBUG
    /// Launch arguments for screenshots. -demoLogged logs two squat sets,
    /// -demoRest also starts the rest timer, -demoPad opens the pad on set 3.
    private func demoSetup() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-exercises") { pickerPreselected = ["Leg press", "Lunge"]; showAddExercise = true }
        guard ["-demoLogged", "-demoRest", "-demoPad"].contains(where: args.contains),
              let squat = store.active?.exercises.first, squat.sets.count >= 3 else { return }
        store.selectedExerciseID = squat.id
        store.rest.askedPermission = true
        // Sets 2 and 3 a little heavier than last time, so the screenshots show a record,
        // the "more than last time" line and a plate load.
        for s in squat.sets[1...2] where !s.done { store.updateSet(squat.id, s.id) { $0.weightKg = 110 } }
        for s in squat.sets.prefix(2) where !s.done { store.toggleDone(squat.id, s.id) }
        store.updateSet(squat.id, squat.sets[1].id) { $0.rpe = 8 }
        if args.contains("-demoRest") {
            store.rest.start(seconds: store.settings.restSeconds, anchor: squat.sets[1].id)
        }
        if args.contains("-demoPad") {
            store.focusField(FieldRef(exID: squat.id, setID: squat.sets[2].id, kind: .weight))
            store.padKey("1"); store.padKey("0"); store.padKey("5")
        }
    }
    #endif
}

/// Weight ruler: drag the tick tape under a fixed needle. Snaps to the plate step,
/// ticks a light haptic per step, keeps its momentum.
struct WeightRuler: View {
    let valueKg: Double
    let lastKg: Double?
    let unit: WeightUnit
    let onChange: (Double) -> Void
    @State private var pos: Int?

    private var step: Double { unit.step }
    private var count: Int { unit == .kg ? 201 : 201 }
    private func index(_ kg: Double) -> Int { min(count - 1, max(0, Int((unit.fromKg(kg) / step).rounded()))) }

    var body: some View {
        let lastIndex = lastKg.map(index)
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        tick(i, last: i == lastIndex).frame(width: 13, height: 80).id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - 6.5), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: 80)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                     .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .overlay { needle.allowsHitTesting(false) }
        .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onAppear { pos = index(valueKg) }
        .onChange(of: pos) { _, p in
            guard let p, p != index(valueKg) else { return }
            onChange(unit.toKg(Double(p) * step))
        }
        .onChange(of: valueKg) { _, v in
            let i = index(v)
            if pos != i { withAnimation(.snappy) { pos = i } }
        }
        .sensoryFeedback(.selection, trigger: pos)
        .accessibilityElement()
        .accessibilityLabel("Weight")
        .accessibilityValue("\(Fmt.number(unit.fromKg(valueKg))) \(unit.rawValue)")
        .accessibilityAdjustableAction { dir in
            let i = index(valueKg) + (dir == .increment ? 1 : -1)
            if (0..<count).contains(i) { onChange(unit.toKg(Double(i) * step)) }
        }
    }

    private func tick(_ i: Int, last: Bool) -> some View {
        let major = i % 2 == 0
        return ZStack {
            Capsule()
                .fill(major ? Color.tallyTickMajor : Color.tallyTickMinor)
                .frame(width: major ? 2 : 1.5, height: major ? 26 : 14)
                .offset(y: major ? -10 : -4)
            if i % 4 == 0 {
                Text(Fmt.number(Double(i) * step))
                    .font(.text(11, .semibold).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .fixedSize()
                    .offset(y: 20)
            }
            if last {
                Circle().strokeBorder(Color.tallyMuted, lineWidth: 1.5)
                    .frame(width: 9, height: 9)
                    .offset(y: -30)
            }
        }
    }

    private var needle: some View {
        ZStack {
            Capsule().fill(Color.tallyAccent).frame(width: 2, height: 40).offset(y: -6)
            Triangle().fill(Color.tallyAccent).frame(width: 10, height: 6).offset(y: -29)
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// Horizontal reps picker: numbers fade with distance, the chosen one sits in a knob.
struct RepsPicker: View {
    let value: Int
    let onChange: (Int) -> Void
    @State private var pos: Int?
    private static let fade: [Double] = [0.8, 0.55, 0.32, 0.14]

    var body: some View {
        let sel = pos ?? value
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(1...60, id: \.self) { n in
                        let d = abs(n - sel)
                        Text("\(n)")
                            .font(.display(d == 0 ? 27 : 19, d == 0 ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(d == 0 ? Color.tallyOnKnob : Color.tallyInk.opacity(Self.fade[min(d - 1, 3)]))
                            .frame(width: 36, height: 64)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.snappy) { pos = n } }
                            .id(n)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, g.size.width / 2 - 18), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pos, anchor: .center)
            .scrollIndicators(.hidden)
        }
        .frame(height: 64)
        .background { Color.clear.frame(width: 52, height: 52).knob(Circle()) }
        .clipShape(Capsule())
        .well(Capsule())
        .onAppear { pos = max(1, min(60, value)) }
        .onChange(of: pos) { _, p in
            guard let p, p != value else { return }
            onChange(p)
        }
        .onChange(of: value) { _, v in
            if pos != v { withAnimation(.snappy) { pos = v } }
        }
        .sensoryFeedback(.selection, trigger: pos)
        .accessibilityElement()
        .accessibilityLabel("Reps")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { dir in
            let n = value + (dir == .increment ? 1 : -1)
            if (1...60).contains(n) { onChange(n) }
        }
    }
}

/// Rest state: big countdown over a well of ticks that go out as time passes.
struct RestPanel: View {
    @Environment(Store.self) private var store
    private let tickCount = 44

    var body: some View {
        let rest = store.rest
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                let remaining = rest.remaining(at: ctx.date)
                let lit = Int((Double(tickCount) * (rest.total > 0 ? remaining / rest.total : 0)).rounded(.up))
                VStack(alignment: .leading, spacing: 26) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text(Fmt.clock(remaining))
                            .font(.display(148, .bold).monospacedDigit())
                            .tracking(-148 * 0.05)
                            .foregroundStyle(Dial.heroFill)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.vertical, -148 * 0.12)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("REST")
                                .font(.text(12, .bold))
                                .tracking(1)
                                .foregroundStyle(Color.tallyAccent)
                            Text("of \(Fmt.clock(rest.total))")
                                .font(.text(14, .medium).monospacedDigit())
                                .foregroundStyle(Color.tallyMuted)
                        }
                        .fixedSize()
                    }
                    .padding(.leading, 18)
                    .padding(.trailing, 24)
                    HStack(spacing: 0) {
                        ForEach(0..<tickCount, id: \.self) { i in
                            let on = i < lit
                            Capsule()
                                .fill(on ? Color.tallyAccent : Color.tallyTickMinor)
                                .frame(width: 2.5, height: on ? 28 : 12)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 28)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .well(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 16)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rest, \(Fmt.clock(remaining)) left of \(Fmt.clock(rest.total))")
            }
            HStack(spacing: 8) {
                capsule("−15 s") { rest.adjust(by: -15) }.accessibilityLabel("Minus 15 seconds")
                capsule(rest.isPaused ? "Resume" : "Pause") { rest.togglePause() }
                capsule("+15 s") { rest.adjust(by: 15) }.accessibilityLabel("Plus 15 seconds")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
    }

    private func capsule(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.text(16, .semibold).monospacedDigit())
                .foregroundStyle(Color.tallyInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .raised(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Side view of one sleeve of a loaded barbell, with the plates for one side and a caption
/// ("25 + 10 + 2.5 per side"). Drawn in a 150 × 100 design box (values from design/mockups/gen3.py).
struct BarbellPlates: View {
    let totalKg: Double
    let unit: WeightUnit
    @Environment(\.colorScheme) private var scheme

    /// TODO: make the bar weight a setting (design/dial-style.md W3: "bar weight from Settings").
    static func barWeight(_ unit: WeightUnit) -> Double { unit == .kg ? 20 : 45 }

    enum Finish { case red, blue, yellow, green, white, steel }

    struct Plate {
        let weight: Double
        let width: CGFloat
        let height: CGFloat
        let finish: Finish
    }

    static let kgPlates: [Plate] = [
        Plate(weight: 25, width: 22, height: 98, finish: .red),
        Plate(weight: 20, width: 20, height: 90, finish: .blue),
        Plate(weight: 15, width: 18, height: 80, finish: .yellow),
        Plate(weight: 10, width: 16, height: 66, finish: .green),
        Plate(weight: 5, width: 12, height: 50, finish: .white),
        Plate(weight: 2.5, width: 9, height: 38, finish: .steel),
        Plate(weight: 1.25, width: 7, height: 30, finish: .steel),
        Plate(weight: 0.5, width: 5, height: 24, finish: .steel),
    ]

    static let lbPlates: [Plate] = [
        Plate(weight: 45, width: 22, height: 98, finish: .blue),
        Plate(weight: 35, width: 18, height: 82, finish: .yellow),
        Plate(weight: 25, width: 16, height: 66, finish: .green),
        Plate(weight: 10, width: 11, height: 46, finish: .white),
        Plate(weight: 5, width: 9, height: 38, finish: .steel),
        Plate(weight: 2.5, width: 7, height: 30, finish: .steel),
        Plate(weight: 1.25, width: 5, height: 24, finish: .steel),
    ]

    /// Plates for one side, heaviest first. Nil when the weight is below the bar.
    static func perSide(_ totalKg: Double, _ unit: WeightUnit) -> [Plate]? {
        var side = (unit.fromKg(totalKg) - barWeight(unit)) / 2
        guard side > -0.001 else { return nil }
        var out: [Plate] = []
        for p in (unit == .kg ? kgPlates : lbPlates) {
            while side >= p.weight - 0.001, out.count < 16 {
                out.append(p)
                side -= p.weight
            }
        }
        return out
    }

    /// "25 + 10 + 2.5 per side"; repeats are grouped ("2 × 25 + 5 per side").
    static func caption(_ plates: [Plate]) -> String {
        guard !plates.isEmpty else { return "Empty bar" }
        var parts: [String] = []
        var i = 0
        while i < plates.count {
            var n = 1
            while i + n < plates.count, plates[i + n].weight == plates[i].weight { n += 1 }
            let w = Fmt.number(plates[i].weight)
            parts.append(n > 1 ? "\(n) × \(w)" : w)
            i += n
        }
        return parts.joined(separator: " + ") + " per side"
    }

    var body: some View {
        if let plates = Self.perSide(totalKg, unit) {
            VStack(spacing: 4) {
                Canvas { ctx, size in draw(ctx, size: size, plates: plates) }
                    .frame(width: 150, height: 100)
                    .shadow(color: scheme == .dark ? Color.black.opacity(0.55) : Color(UIColor(hex: 0x3C280A, alpha: 0.28)),
                            radius: scheme == .dark ? 7 : 6, y: 8)
                Text(Self.caption(plates))
                    .font(.text(12, .medium).monospacedDigit())
                    .foregroundStyle(Color.tallyMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 156)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(plates.isEmpty ? "Empty bar" : "Plates per side: \(plates.map { Fmt.number($0.weight) }.joined(separator: ", ")) \(unit.rawValue)")
        }
    }

    private static func c(_ hex: UInt32) -> Color { Color(UIColor(hex: hex)) }

    private func colors(_ f: Finish) -> (Color, Color) {
        switch f {
        case .red: (Self.c(0xFF5A3A), Self.c(0xC21F12))
        case .blue: (Self.c(0x4C8EFF), Self.c(0x1C4CB4))
        case .yellow: (Self.c(0xFFD84D), Self.c(0xC9951A))
        case .green: (Self.c(0x4FD071), Self.c(0x1E8A3D))
        case .white: (Self.c(0xFFFFFF), Self.c(0xCFCAC3))
        case .steel: scheme == .dark ? (Self.c(0xF4F2EF), Self.c(0xA9A6A2)) : (Self.c(0x4A4541), Self.c(0x1F1C1A))
        }
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, plates: [Plate]) {
        let k = min(size.width / 150, size.height / 100)
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: x * k, y: y * k, width: w * k, height: h * k)
        }
        func across(_ a: Color, _ b: Color, _ rect: CGRect) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: [a, b]),
                            startPoint: CGPoint(x: rect.minX, y: rect.midY), endPoint: CGPoint(x: rect.maxX, y: rect.midY))
        }
        func steel(_ rect: CGRect) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: [.init(color: Self.c(0x8E8D8B), location: 0),
                                             .init(color: Self.c(0xE9E7E4), location: 0.45),
                                             .init(color: Self.c(0x5E5D5B), location: 1)]),
                            startPoint: CGPoint(x: rect.midX, y: rect.minY), endPoint: CGPoint(x: rect.midX, y: rect.maxY))
        }

        // Bar shaft fading in from the left, shoulder, sleeve.
        let shaft = r(0, 46.5, 44, 7)
        ctx.fill(Path(shaft), with: across(Self.c(0x8E8D8B).opacity(0), Self.c(0x8E8D8B), shaft))
        let shoulder = r(44, 40, 9, 20)
        ctx.fill(Path(roundedRect: shoulder, cornerRadius: 2 * k), with: steel(shoulder))
        let sleeve = r(53, 44, 96, 12)
        ctx.fill(Path(roundedRect: sleeve, cornerRadius: 2 * k), with: steel(sleeve))

        // Plates in loading order, squeezed if a heavy load would run off the sleeve.
        let gap: CGFloat = 3
        let collarWidth: CGFloat = 12
        let need = plates.reduce(CGFloat(0)) { $0 + $1.width + gap } + collarWidth
        let squeeze = min(1, 91 / max(need, 1))
        var x: CGFloat = 56
        for p in plates {
            let w = p.width * squeeze
            let y = 50 - p.height / 2
            let plate = r(x, y, w, p.height)
            let (a, b) = colors(p.finish)
            ctx.fill(Path(roundedRect: plate, cornerRadius: min(3.5, w / 2) * k), with: across(a, b, plate))
            if w >= 5 {
                let stripe = r(x + 1.5 * squeeze, y + 3, max(1, 2 * squeeze), p.height - 6)
                ctx.fill(Path(roundedRect: stripe, cornerRadius: 1 * k), with: .color(.white.opacity(0.28)))
            }
            x += w + gap * squeeze
        }

        // Collar.
        let collar = r(x, 37, collarWidth * max(squeeze, 0.6), 26)
        ctx.fill(Path(roundedRect: collar, cornerRadius: 3 * k), with: steel(collar))
    }
}
