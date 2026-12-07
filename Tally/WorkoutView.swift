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
                .padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let ex {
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
                .padding(.top, 2)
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

    /// The exercise rail: every exercise as a card with its name and set progress, so the
    /// others stay visible (and one tap away) next to the big numeral. The current one is the
    /// cream knob; the one to go to next (the next exercise, wrapping round, with sets left,
    /// which makes supersets and circuits A → B → A easy) says "Next".
    private func tabs(_ w: Workout, selected: UUID?) -> some View {
        let next = upNext(after: selected, in: w)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                        let isSel = e.id == selected
                        Button { select(e.id) } label: {
                            exerciseCard(e, current: isSel, next: e.id == next)
                        }
                        .buttonStyle(PressStyle())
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
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(exerciseA11y(e, current: isSel, next: e.id == next))
                        .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
                    }
                    Button { store.padDone(); showAddExercise = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.tallyMuted)
                            .frame(width: 44, height: 58)
                            .raised(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Add exercise")
                }
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 14)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onChange(of: selected) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    /// One card of the rail: name on top, set pips and "done/planned" below.
    private func exerciseCard(_ e: ExerciseEntry, current: Bool, next: Bool) -> some View {
        let done = e.sets.filter(\.done).count
        let total = e.sets.count
        let finished = total > 0 && done == total
        let ink = current ? Color.tallyOnKnob : Color.tallyInk
        let sub = current ? Color.tallyOnKnob.opacity(0.6) : Color.tallyMuted
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if current { Circle().fill(Color.tallyAccent).frame(width: 6, height: 6) }
                Text(e.name)
                    .font(.text(15, .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            HStack(spacing: 6) {
                if finished {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                    Text("Done").font(.text(12, .semibold))
                } else {
                    if total > 0 && total <= 8 {
                        HStack(spacing: 3) {
                            ForEach(0..<total, id: \.self) { k in
                                Capsule()
                                    .fill(k < done ? ink : sub.opacity(0.35))
                                    .frame(width: 8, height: 4)
                            }
                        }
                    }
                    Text("\(done)/\(total)")
                        .font(.text(12, .semibold).monospacedDigit())
                    if next {
                        Text("Next")
                            .font(.text(12, .bold))
                            .foregroundStyle(ink)
                    }
                }
            }
            .foregroundStyle(sub)
        }
        .padding(.horizontal, 14)
        .frame(minWidth: 92, maxWidth: 200, minHeight: 58, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: 200, alignment: .leading)
        .background {
            if current { Color.clear.knob(shape) } else { Color.clear.raised(shape) }
        }
        .contentShape(shape)
    }

    private func exerciseA11y(_ e: ExerciseEntry, current: Bool, next: Bool) -> String {
        let done = e.sets.filter(\.done).count
        var parts = [e.name, "\(done) of \(e.sets.count) sets done"]
        if current { parts.append("current") } else if next { parts.append("up next") }
        return parts.joined(separator: ", ")
    }

    /// The exercise to do after `id`, without any superset data in the model:
    /// among the other exercises that are under way and have sets left, the one furthest behind
    /// (fewest sets logged; ties go to the next in order, wrapping round). That gives A → B → A
    /// for a superset and A → B → C → A for a circuit. With none under way, the next exercise in
    /// order with sets left (straight sets).
    private func upNext(after id: UUID?, in w: Workout) -> UUID? {
        guard let id, let i = w.exercises.firstIndex(where: { $0.id == id }), w.exercises.count > 1 else { return nil }
        let n = w.exercises.count
        let others = (1..<n).map { w.exercises[(i + $0) % n] }.filter { $0.sets.contains { !$0.done } }
        let started = others.filter { $0.sets.contains(where: \.done) }
        if let behind = started.min(by: { $0.sets.filter(\.done).count < $1.sets.filter(\.done).count }) {
            return behind.id
        }
        return others.first?.id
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
        .scrollClipDisabled()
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
        let load = LoadGraphic.kind(equipment: store.info(ex.name)?.equipment, type: type)
        let lastDone = lastSet?.done == true ? lastSet : nil
        VStack(alignment: .leading, spacing: 0) {
            if fields.contains(.weight) {
                let kg = s.weightKg ?? sug.weightKg
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 10) {
                        numeral(FieldRef(exID: ex.id, setID: s.id, kind: .weight),
                                value: Fmt.number(unit.fromKg(kg ?? 0)), unit: type.weightLabel(unit),
                                size: 124, inset: 0, expand: false, splitFraction: true)
                        lastLine(lastSet, type: type, unit: unit, now: SetEntry(weightKg: kg))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let load {
                        LoadGraphic(kind: load, value: kg ?? 0, last: lastDone?.weightKg, unit: unit)
                            .id(key)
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
                let reps = s.reps ?? sug.reps
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 10) {
                        numeral(FieldRef(exID: ex.id, setID: s.id, kind: .reps),
                                value: reps.map(String.init) ?? "0", unit: "reps", inset: 0, expand: false)
                        lastLine(lastSet, type: type, unit: unit, now: SetEntry(reps: reps))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let load {
                        LoadGraphic(kind: load, value: Double(reps ?? 0), last: lastDone?.reps.map { Double($0) }, unit: unit)
                            .id(key)
                    }
                }
                .padding(.leading, 24)
                .padding(.trailing, 12)
            } else {
                // Duration: the ring sits beside the time. Distance: the track sits under the two
                // fields, beside the last-time line. Both compare with the same set of last time,
                // like every other type, so the drawing and the line under it agree.
                let seconds = s.seconds ?? sug.seconds
                let metres = s.distanceM ?? sug.distanceM
                let graphic: LoadGraphic? = load.map { kind in
                    if fields.contains(.distance) {
                        return LoadGraphic(kind: kind, value: metres ?? 0, last: lastDone?.distanceM, unit: unit)
                    }
                    return LoadGraphic(kind: kind, value: Double(seconds ?? 0),
                                       last: lastDone?.seconds.map { Double($0) }, unit: unit)
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(fields, id: \.self) { k in
                        otherField(ex.id, s, sug, k, unit: unit)
                    }
                    if let graphic, fields.count == 1 {
                        graphic.id(key)
                    }
                }
                .padding(.leading, 24)
                .padding(.trailing, graphic != nil && fields.count == 1 ? 12 : 24)
                HStack(alignment: .bottom, spacing: 8) {
                    lastLine(lastSet, type: type, unit: unit, now: SetEntry(seconds: seconds, distanceM: metres))
                    Spacer(minLength: 0)
                    if let graphic, fields.count > 1 {
                        graphic.id(key)
                    }
                }
                .padding(.leading, 24)
                .padding(.trailing, 12)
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

    /// Under the hero: "↑ 2.5 kg more than last time" when today's value beats last time
    /// ("↓ 5 kg less assist", "↑ 2 reps more", "↑ 15 s longer", "↑ 0.2 km further"), otherwise
    /// "Last time 92.5 × 8". Nothing when there is no last time. `now` holds the values shown.
    @ViewBuilder
    private func lastLine(_ last: SetEntry?, type: LogType, unit: WeightUnit, now: SetEntry) -> some View {
        if let l = last, l.done {
            if let g = gain(over: l, now: now, type: type, unit: unit) {
                HStack(spacing: 6) {
                    Image(systemName: g.down ? "arrow.down" : "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.tallyAccent)
                    Text(g.amount)
                        .font(.text(14, .semibold).monospacedDigit())
                        .foregroundStyle(Color.tallyInk)
                    Text(g.tail)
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

    /// How far today's value is past last time's in the better direction, or nil when it is not.
    private func gain(over l: SetEntry, now: SetEntry, type: LogType, unit: WeightUnit)
        -> (down: Bool, amount: String, tail: String)? {
        switch type {
        case .weightReps, .weightedBodyweight, .assistedBodyweight:
            guard let a = now.weightKg, let b = l.weightKg else { return nil }
            let diff = unit.fromKg(a) - unit.fromKg(b)
            if type == .assistedBodyweight {
                // Less assistance is the better direction.
                guard diff < -0.001 else { return nil }
                return (true, "\(Fmt.number(-diff)) \(unit.rawValue)", "less assist than last time")
            }
            guard diff > 0.001 else { return nil }
            return (false, "\(Fmt.number(diff)) \(unit.rawValue)", "more than last time")
        case .reps:
            guard let a = now.reps, let b = l.reps, a > b else { return nil }
            return (false, "\(a - b) \(a - b == 1 ? "rep" : "reps")", "more than last time")
        case .duration:
            guard let a = now.seconds, let b = l.seconds, a > b else { return nil }
            return (false, a - b < 60 ? "\(a - b) s" : Fmt.clock(Double(a - b)), "longer than last time")
        case .distanceDuration:
            guard let a = now.distanceM, let b = l.distanceM else { return nil }
            let diff = ((unit.fromMetres(a) - unit.fromMetres(b)) * 100).rounded() / 100
            guard diff > 0.001 else { return nil }
            return (false, "\(Fmt.number(diff)) \(unit.distanceLabel)", "further than last time")
        }
    }

    /// The hero numeral with its unit on the baseline. Tap to type.
    /// With `splitFraction`, the fractional part (".5") is drawn small above the unit, in a
    /// column whose width is always reserved, so the integer keeps one size while the value
    /// alternates between whole and half numbers (e.g. dragging the weight ruler). The integer
    /// is right-aligned in a box at least three digits wide, so crossing 100 doesn't move anything.
    private func numeral(_ ref: FieldRef, value: String, unit: String, size: CGFloat = 112,
                         inset: CGFloat = 24, expand: Bool = true, splitFraction: Bool = false) -> some View {
        let isActive = store.pad.focus == ref
        let typed = ref.kind == .seconds ? Int(store.pad.text).map { Fmt.clock(Double(($0 / 100) * 60 + $0 % 100)) } ?? "" : store.pad.text
        let shown = isActive ? (typed.isEmpty ? value : typed) : value
        let fill = isActive && store.pad.text.isEmpty ? AnyShapeStyle(Color.tallyMuted) : AnyShapeStyle(Dial.heroFill)
        let dot = splitFraction ? shown.firstIndex(of: ".") : nil
        let whole = dot.map { String(shown[..<$0]) } ?? shown
        let fraction = dot.map { String(shown[$0...]) } ?? ""
        let digits = splitFraction && whole.isEmpty ? "0" : whole
        let pad = splitFraction ? String(repeating: "0", count: max(0, 3 - digits.count)) : ""
        let fracSize = (size * 0.3).rounded()
        return Button { store.focusField(ref) } label: {
            HStack(alignment: splitFraction ? .lastTextBaseline : .firstTextBaseline, spacing: splitFraction ? 4 : 8) {
                // Pad to three digits with invisible zeros: one string, so 97 and 100 get the same
                // width and the same minimumScaleFactor shrink, and nothing moves crossing 100.
                Text("\(Text(pad).foregroundStyle(.clear))\(digits)")
                    .font(.display(size, .bold).monospacedDigit())
                    .tracking(-size * 0.05)
                    .foregroundStyle(fill)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.vertical, size > 100 ? -size * 0.12 : 0)
                if splitFraction {
                    VStack(alignment: .leading, spacing: 0) {
                        ZStack(alignment: .leading) {
                            Text(".5").hidden()
                            Text(fraction)
                        }
                        .font(.display(fracSize, .bold).monospacedDigit())
                        .tracking(-fracSize * 0.05)
                        .foregroundStyle(fill)
                        .lineLimit(1)
                        .fixedSize()
                        Text(unit)
                            .font(.text(size > 60 ? 18 : 15, .semibold))
                            .foregroundStyle(Color.tallyMuted)
                    }
                    .layoutPriority(1)
                } else {
                    Text(unit)
                        .font(.text(size > 60 ? 18 : 15, .semibold))
                        .foregroundStyle(Color.tallyMuted)
                        .layoutPriority(1)
                }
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

    /// The exercise the rail marks "Next" (wraps round, skips finished ones).
    private func nextExercise(after ex: ExerciseEntry, in w: Workout) -> ExerciseEntry? {
        upNext(after: ex.id, in: w).flatMap { id in w.exercises.first { $0.id == id } }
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
    /// Launch arguments for screenshots. -demoLogged logs two sets of the first exercise (Squat),
    /// -demoRest also starts the rest timer, -demoPad opens the pad on set 3.
    /// -demoExercise "<library name>" (with any of those) does the same on that exercise instead,
    /// adding it to the workout if needed, e.g. "Incline dumbbell press", "Leg press", "Lat pulldown".
    /// An exercise without history first gets three earlier sessions (Store.seedDemoHistory).
    /// -demoUnit lb (read in Store.demoArguments) shows everything in pounds.
    private func demoSetup() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-exercises") { pickerPreselected = ["Leg press", "Lunge"]; showAddExercise = true }
        guard ["-demoLogged", "-demoRest", "-demoPad"].contains(where: args.contains) else { return }
        // -demoAdd "A,B": add more exercises to the live workout (rail overflow, long names).
        if let i = args.firstIndex(of: "-demoAdd"), i + 1 < args.count, store.active != nil {
            let names = args[i + 1].split(separator: ",").map { String($0) }
            let have = Set(store.active?.exercises.map(\.name) ?? [])
            store.addExercises(names.filter { !have.contains($0) })
        }
        var target = store.active?.exercises.first
        if let i = args.firstIndex(of: "-demoExercise"), i + 1 < args.count {
            let name = args[i + 1]
            if let e = store.active?.exercises.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                target = e
            } else if store.active != nil {
                store.seedDemoHistory(name)
                store.addExercises([name])
                target = store.active?.exercises.last
            }
        }
        guard let ex = target, ex.sets.count >= 3 else { return }
        store.selectedExerciseID = ex.id
        store.rest.askedPermission = true
        // Sets 2 and 3 a little better than last time, so the screenshots show a record, the "more
        // than last time" line and the load drawing over last time's ghost: the next multiple of 5 kg
        // (the next bell, 4 kg up, for kettlebells; 5 kg less for assistance), 2 more reps, 15 s
        // longer or 200 m further.
        let last = store.lastSets(for: ex.name)
        let better: (inout SetEntry) -> Void
        switch store.logType(ex.name) {
        case .weightReps, .weightedBodyweight:
            // In the shown unit: 5 kg or 10 lb steps (the next bell: 4 kg, or 10 lb).
            let unit = store.settings.unit
            let step: Double = unit == .kg ? 5 : 10
            let lastTop = unit.fromKg(last.compactMap(\.weightKg).max() ?? 0)
            let bell = store.info(ex.name)?.equipment == .kettlebell
            let heavier = bell ? lastTop + (unit == .kg ? 4 : 10) : ((lastTop + 0.01) / step).rounded(.down) * step + step
            better = { if lastTop > 0 { $0.weightKg = unit.toKg(heavier) } }
        case .assistedBodyweight:
            let unit = store.settings.unit
            let step: Double = unit == .kg ? 5 : 10
            let lastLow = unit.fromKg(last.compactMap(\.weightKg).min() ?? 0)
            better = { if lastLow > step { $0.weightKg = unit.toKg(((lastLow - 0.01) / step).rounded(.up) * step - step) } }
        case .reps:
            let top = last.compactMap(\.reps).max()
            better = { if let top { $0.reps = top + 2 } }
        case .duration:
            let top = last.compactMap(\.seconds).max()
            better = { if let top { $0.seconds = top + 15 } }
        case .distanceDuration:
            let top = last.compactMap(\.distanceM).max()
            let time = last.compactMap(\.seconds).max()
            better = { if let top { $0.distanceM = top + 200; $0.seconds = time } }
        }
        for s in ex.sets[1...2] where !s.done { store.updateSet(ex.id, s.id, better) }
        for s in ex.sets.prefix(2) where !s.done { store.toggleDone(ex.id, s.id) }
        store.updateSet(ex.id, ex.sets[1].id) { $0.rpe = 8 }
        if args.contains("-demoRest") {
            store.rest.start(seconds: store.settings.restSeconds, anchor: ex.sets[1].id)
        }
        if args.contains("-demoPad") {
            store.focusField(FieldRef(exID: ex.id, setID: ex.sets[2].id, kind: .weight))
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
