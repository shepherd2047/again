import Foundation
import Observation
import UIKit
import os

/// State of the custom number pad (not persisted).
@Observable @MainActor
final class PadState {
    var focus: FieldRef?
    var text: String = ""
    /// The first digit typed after focusing replaces the existing value.
    var replaceNext = true
    var showRPE = false
}

enum AppTab: String { case workout, dashboard, history, progress }

@Observable @MainActor
final class Store {
    var finished: [Workout] = [] { didSet { statsCache = nil; recordCache = nil; finishedVersion &+= 1; setNeedsSave() } }
    var active: Workout? { didSet { setNeedsSave() } }
    var settings = Settings() { didSet { setNeedsSave() } }
    var templates: [Template] = [] { didSet { setNeedsSave() } }
    // Log types come from custom exercises, so the derived history does too.
    var customExercises: [ExerciseInfo] = [] { didSet { statsCache = nil; recordCache = nil; customVersion &+= 1; setNeedsSave() } }
    /// Set when the save file could not be read or written; shown once as an alert.
    var storageProblem: String?
    /// The workout just finished, shown in the summary sheet.
    var summary: Workout?
    /// Exercise shown on the focus screen (not persisted).
    var selectedExerciseID: UUID?
    /// Selected tab (not persisted).
    var tab: AppTab = .workout

    let pad = PadState()
    let rest = RestTimer()

    @ObservationIgnored private var loading = false
    /// Changes not yet handed to the writer.
    @ObservationIgnored private var needsSave = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var reportedWriteFailure = false
    /// True while the save file exists but cannot be used: nothing is written until it can.
    @ObservationIgnored private var saveDisabled = false
    /// The save file exists but could not be read (phone not yet unlocked, I/O error). It is left
    /// untouched, and loading is tried again when protected data becomes available or the app
    /// becomes active.
    @ObservationIgnored private var readFailed = false
    private static let readFailedMessage = "Your workout data can't be opened right now. Nothing was changed, and changes made now will not be saved. Close and reopen the app."
    /// Encodes and writes off the main thread, one snapshot at a time, in order.
    private static let writer = DispatchQueue(label: "tally.store.writer", qos: .utility)
    private static let log = Logger(subsystem: "app.tally", category: "store")
    @ObservationIgnored var statsCache: HistoryStats?
    /// Bumped with every change to `finished`, so caches keyed by `historyVersion` notice an edit as well as an add.
    @ObservationIgnored private var finishedVersion = 0
    @ObservationIgnored private var customVersion = 0
    @ObservationIgnored var recordCache: RecordIndex?
    /// Changes whenever anything derived from history may change (a finished workout added, edited
    /// or removed, or a custom exercise changed). Key caches by this, never by `finished.count`.
    var historyVersion: Int { finishedVersion &* 31 &+ customVersion }

    /// The whole save file (`tally.json`). Internal so tests can read and write it.
    struct Snapshot: Codable {
        var finished: [Workout]
        var active: Workout?
        var settings: Settings
        var templates: [Template] = []
        var customExercises: [ExerciseInfo] = []

        init(finished: [Workout], active: Workout?, settings: Settings,
             templates: [Template], customExercises: [ExerciseInfo]) {
            self.finished = finished; self.active = active; self.settings = settings
            self.templates = templates; self.customExercises = customExercises
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            finished = try c.decodeIfPresent([Workout].self, forKey: .finished) ?? []
            active = try c.decodeIfPresent(Workout.self, forKey: .active)
            settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
            templates = try c.decodeIfPresent([Template].self, forKey: .templates) ?? []
            customExercises = try c.decodeIfPresent([ExerciseInfo].self, forKey: .customExercises) ?? []
        }
    }

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("tally.json")
    }

    init() {
        load()
        // Leaving the app is the last safe moment: write whatever is pending before suspension.
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.flushSave() }
            }
        }
        // A launch before the phone's first unlock cannot read the file; try again once it can.
        for name in [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.retryLoad() }
            }
        }
    }

    // MARK: Persistence

    private func load() {
        loading = true
        // Only write after loading when loading itself changed something (first run, demo data).
        // A file that was read fine is left alone; one that could not be read is never overwritten.
        var changed = true
        defer {
            loading = false
            needsSave = false
            if changed { setNeedsSave() }
        }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-noSeed") {
            try? FileManager.default.removeItem(at: Self.fileURL)
            demoArguments(args)
            if args.contains("-addSampleData") { addSampleData() }
            return
        }
        if args.contains("-demoData") {
            seed()
            demoArguments(args)
            return
        }
        #endif
        let url = Self.fileURL
        if FileManager.default.fileExists(atPath: url.path) {
            // Reading and decoding fail for different reasons. Only data that was read and is not
            // valid is set aside; a file that cannot be read right now is a healthy file until
            // proven otherwise, so it is left exactly where it is and nothing is written over it.
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                Self.log.error("read failed: \(String(describing: error), privacy: .public)")
                readFailed = true
                saveDisabled = true
                if storageProblem == nil { storageProblem = Self.readFailedMessage }
                return
            }
            do {
                let snap = try JSONDecoder().decode(Snapshot.self, from: data)
                finished = snap.finished
                active = snap.active
                settings = snap.settings
                templates = snap.templates
                customExercises = snap.customExercises
                changed = false
            } catch {
                // Keep the unreadable file under another name and start empty, so the next save
                // cannot replace the only copy of the history.
                Self.log.error("decode failed: \(String(describing: error), privacy: .public)")
                let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
                let backup = url.deletingLastPathComponent().appendingPathComponent("tally-unreadable-\(stamp).json")
                do {
                    try FileManager.default.moveItem(at: url, to: backup)
                    storageProblem = "Your workout data could not be read, so the app has started empty. Nothing was deleted: the old file is kept as a backup."
                } catch {
                    // Could not set it aside either: never write over it in this run.
                    saveDisabled = true
                    storageProblem = "Your workout data could not be read. It has been left untouched, and changes made now will not be saved."
                }
            }
        } else {
            #if DEBUG
            seed()
            #endif
        }
        #if DEBUG
        demoArguments(args)
        // Screenshot and demo flags may have changed the state just loaded.
        if args.dropFirst().contains(where: { $0.hasPrefix("-") }) { changed = true }
        #endif
        if ProcessInfo.processInfo.arguments.contains("-addSampleData"), !hasSampleData { addSampleData(); changed = true }
    }

    /// Loads again after a read failure. On success the file's contents replace whatever is on
    /// screen (none of it was saved) and saving resumes.
    private func retryLoad() {
        guard readFailed else { return }
        readFailed = false
        saveDisabled = false
        if let f = pad.focus { releaseSet(f.setID) }
        load()
        if !readFailed, storageProblem == Self.readFailedMessage { storageProblem = nil }
    }

    /// Marks the store changed. Changes within a short pause are written together, off the main
    /// thread; `flushSave()` writes at once (a logged set, a finished workout, leaving the app).
    private func setNeedsSave() {
        guard !loading, !saveDisabled else { return }
        needsSave = true
        guard saveTask == nil else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveTask = nil
            self?.writeSnapshot(wait: false)
        }
    }

    /// Writes pending changes now. Encoding and the file write still happen off the main thread,
    /// except with `wait` (the app is about to be suspended).
    func flushSave(wait: Bool = true) {
        saveTask?.cancel()
        saveTask = nil
        writeSnapshot(wait: wait)
    }

    private func writeSnapshot(wait: Bool) {
        guard needsSave, !saveDisabled else {
            if wait { Self.writer.sync {} }
            return
        }
        needsSave = false
        // Copying the snapshot is cheap (copy-on-write arrays); the encode is the slow part.
        let snap = snapshot
        let url = Self.fileURL
        let work = { [weak self] in
            do {
                let data = try JSONEncoder().encode(snap)
                try data.write(to: url, options: .atomic)
            } catch {
                Self.log.error("save failed: \(String(describing: error), privacy: .public)")
                Task { @MainActor in self?.saveFailed() }
            }
        }
        if wait { Self.writer.sync(execute: work) } else { Self.writer.async(execute: work) }
    }

    /// A failed write stays pending and is retried with the next change; the user is told once.
    private func saveFailed() {
        needsSave = true
        guard !reportedWriteFailure else { return }
        reportedWriteFailure = true
        storageProblem = "Your latest changes could not be saved. Check that the phone has free space."
    }

    private var snapshot: Snapshot {
        Snapshot(finished: finished, active: active, settings: settings,
                 templates: templates, customExercises: customExercises)
    }

    /// Writes every workout, template and setting to a JSON file for the share sheet.
    func exportFile() -> URL? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(snapshot) else { return nil }
        let day = Date.now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Again workouts \(day).json")
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }

    // MARK: Lookup

    func exercise(_ exID: UUID) -> ExerciseEntry? {
        active?.exercises.first { $0.id == exID }
    }

    func set(_ exID: UUID, _ setID: UUID) -> SetEntry? {
        exercise(exID)?.sets.first { $0.id == setID }
    }

    /// Sets of the same exercise in the most recent finished workout.
    func lastSets(for name: String) -> [SetEntry] {
        let onlyName = settings.lastTime == .sameName ? active?.name : nil
        for w in finished.sorted(by: { $0.start > $1.start }) {
            if let onlyName, w.name.caseInsensitiveCompare(onlyName) != .orderedSame { continue }
            if let e = w.exercises.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                return e.sets
            }
        }
        return []
    }

    /// Placeholder values for a set: last session's same set, else the set above.
    func suggestion(_ exID: UUID, index: Int) -> SetEntry {
        var out = SetEntry()
        guard let ex = exercise(exID) else { return out }
        let last = lastSets(for: ex.name)
        if index < last.count {
            let l = last[index]
            out.weightKg = l.weightKg; out.reps = l.reps; out.seconds = l.seconds; out.distanceM = l.distanceM
        }
        if index > 0, index - 1 < ex.sets.count {
            let above = ex.sets[index - 1]
            if out.weightKg == nil { out.weightKg = above.weightKg }
            if out.reps == nil { out.reps = above.reps }
            if out.seconds == nil { out.seconds = above.seconds }
            if out.distanceM == nil { out.distanceM = above.distanceM }
        }
        return out
    }

    /// The log type of an exercise by name (custom first, then built-in; weight × reps if unknown).
    func logType(_ name: String) -> LogType { info(name)?.type ?? .weightReps }

    /// The log type of an exercise in the live workout.
    func logType(ex exID: UUID) -> LogType { exercise(exID).map { logType($0.name) } ?? .weightReps }

    /// First set of the exercise that is not logged yet.
    func currentSetIndex(_ exID: UUID) -> Int? {
        exercise(exID)?.sets.firstIndex { !$0.done }
    }

    // MARK: Mutations

    /// Stepper: moves a value by the unit step (2.5 kg / 5 lb) or by 1 rep,
    /// starting from the shown value (the set's own, else its suggestion).
    func stepValue(_ exID: UUID, _ setID: UUID, _ kind: FieldKind, _ sign: Double) {
        guard let idx = exercise(exID)?.sets.firstIndex(where: { $0.id == setID }),
              let s = set(exID, setID) else { return }
        let sug = suggestion(exID, index: idx)
        let unit = settings.unit
        switch kind {
        case .weight:
            let base = (s.weightKg ?? sug.weightKg).map(unit.fromKg) ?? 0
            let kg = unit.toKg(max(0, base + sign * unit.step))
            updateSet(exID, setID) { $0.weightKg = kg }
        case .reps:
            let reps = max(0, (s.reps ?? sug.reps ?? 0) + Int(sign))
            updateSet(exID, setID) { $0.reps = reps }
        case .seconds:
            let secs = max(0, (s.seconds ?? sug.seconds ?? 0) + Int(sign) * 15)
            updateSet(exID, setID) { $0.seconds = secs }
        case .distance:
            let base = (s.distanceM ?? sug.distanceM).map(unit.fromMetres) ?? 0
            let v = max(0, ((base + sign * 0.1) * 10).rounded() / 10)
            updateSet(exID, setID) { $0.distanceM = unit.toMetres(v) }
        }
    }

    @discardableResult
    func logCurrentSet(_ exID: UUID) -> Bool {
        let setID: UUID
        if let f = pad.focus, f.exID == exID, set(exID, f.setID)?.done == false {
            setID = f.setID
        } else if let i = currentSetIndex(exID), let id = exercise(exID)?.sets[i].id {
            setID = id
        } else {
            return false
        }
        padDone()
        guard toggleDone(exID, setID) else { return false }
        if settings.restSeconds > 0 {
            rest.start(seconds: settings.restSeconds, anchor: setID)
        }
        flushSave(wait: false)
        return true
    }

    func unlog(_ exID: UUID, _ setID: UUID) {
        guard set(exID, setID)?.done == true else { return }
        toggleDone(exID, setID)
        rest.stopIfAnchored(setID)
    }

    func updateExercise(_ exID: UUID, _ change: (inout ExerciseEntry) -> Void) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == exID }) else { return }
        change(&active!.exercises[i])
    }

    func updateSet(_ exID: UUID, _ setID: UUID, _ change: (inout SetEntry) -> Void) {
        updateExercise(exID) { ex in
            guard let j = ex.sets.firstIndex(where: { $0.id == setID }) else { return }
            change(&ex.sets[j])
        }
    }

    /// Returns true if the set is now done.
    @discardableResult
    func toggleDone(_ exID: UUID, _ setID: UUID) -> Bool {
        guard let idx = exercise(exID)?.sets.firstIndex(where: { $0.id == setID }) else { return false }
        let sug = suggestion(exID, index: idx)
        var nowDone = false
        updateSet(exID, setID) { s in
            if s.done {
                s.done = false
            } else {
                if s.weightKg == nil { s.weightKg = sug.weightKg }
                if s.reps == nil { s.reps = sug.reps }
                if s.seconds == nil { s.seconds = sug.seconds }
                if s.distanceM == nil { s.distanceM = sug.distanceM }
                s.done = true
                s.loggedAt = .now
                nowDone = true
            }
        }
        return nowDone
    }

    func addSet(_ exID: UUID) {
        updateExercise(exID) { ex in
            let last = ex.sets.last
            ex.sets.append(SetEntry(weightKg: last?.weightKg, reps: last?.reps))
        }
    }

    func removeLastSet(_ exID: UUID) {
        guard let last = exercise(exID)?.sets.last else { return }
        releaseSet(last.id)
        updateExercise(exID) { $0.sets.removeLast() }
    }

    /// Moves the exercise one place earlier (left in the strip).
    func moveUp(_ exID: UUID) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == exID }), i > 0 else { return }
        active!.exercises.swapAt(i, i - 1)
    }

    func removeExercise(_ exID: UUID) {
        exercise(exID)?.sets.forEach { releaseSet($0.id) }
        active?.exercises.removeAll { $0.id == exID }
    }

    func addExercise(name: String) {
        addExercises([name])
    }

    /// The exercise the live screen shows: the selected one, else the first with sets left.
    /// Shared with the workout bar on the other tabs, so both name the same exercise.
    func currentExercise(in w: Workout) -> ExerciseEntry? {
        if let id = selectedExerciseID, let e = w.exercises.first(where: { $0.id == id }) { return e }
        return w.exercises.first { $0.sets.contains { !$0.done } } ?? w.exercises.first
    }

    /// The exercise to go to next. Among the others with sets left, the one under way that is
    /// furthest behind (fewest sets logged; ties go to the next in order, wrapping round). That
    /// gives A → B → A for a superset and A → B → C → A for a circuit. With none under way,
    /// the next exercise in order with sets left (straight sets).
    func upNext(after id: UUID?, in w: Workout) -> UUID? {
        guard let id, let i = w.exercises.firstIndex(where: { $0.id == id }), w.exercises.count > 1 else { return nil }
        let n = w.exercises.count
        let others = (1..<n).map { w.exercises[(i + $0) % n] }.filter { $0.sets.contains { !$0.done } }
        let started = others.filter { $0.sets.contains(where: \.done) }
        if let behind = started.min(by: { $0.sets.filter(\.done).count < $1.sets.filter(\.done).count }) {
            return behind.id
        }
        return others.first?.id
    }

    /// Appends exercises with three empty sets each and selects the first one added.
    func addExercises(_ names: [String]) {
        let new = names.map { ExerciseEntry(name: $0, sets: (0..<3).map { _ in SetEntry() }) }
        active?.exercises.append(contentsOf: new)
        if let first = new.first { selectedExerciseID = first.id }
    }

    /// Starts a workout with these exercises and set counts. Sets stay empty;
    /// the live screen fills placeholders from last time.
    func begin(name: String, items: [(String, Int)]) {
        padDone()
        rest.skip()
        var w = Workout(name: name, start: .now)
        w.exercises = items.map { n, c in ExerciseEntry(name: n, sets: (0..<max(1, c)).map { _ in SetEntry() }) }
        selectedExerciseID = nil
        active = w
        tab = .workout
    }

    func start(_ t: Template) {
        begin(name: t.name, items: t.items.map { ($0.exerciseName, $0.sets) })
    }

    func repeatWorkout(_ w: Workout) {
        begin(name: w.name, items: w.exercises.map { ($0.name, $0.sets.count) })
    }

    func startEmpty() {
        active = Workout(name: Workout.defaultName(), start: .now)
    }

    /// Removes a workout that was just finished (from the summary sheet).
    func discardFinished(_ id: UUID) {
        finished.removeAll { $0.id == id }
        summary = nil
    }

    func discard() {
        padDone()
        rest.skip()
        active = nil
    }

    func finish() {
        guard var w = active else { return }
        padDone()
        rest.skip()
        for i in w.exercises.indices {
            w.exercises[i].sets.removeAll { !$0.done }
        }
        w.exercises.removeAll { $0.sets.isEmpty }
        w.end = .now
        finished.append(w)
        active = nil
        summary = w
        flushSave(wait: false)
    }

    /// Closes the pad and stops the rest timer if they point at a set about to disappear.
    private func releaseSet(_ setID: UUID) {
        if pad.focus?.setID == setID { padDone() }
        rest.stopIfAnchored(setID)
    }
}

// MARK: - Number pad

extension Store {
    func focusField(_ ref: FieldRef) {
        selectedExerciseID = ref.exID
        pad.focus = ref
        pad.text = currentText(ref)
        pad.replaceNext = true
    }

    private func currentText(_ ref: FieldRef) -> String {
        guard let s = set(ref.exID, ref.setID) else { return "" }
        switch ref.kind {
        case .weight: return s.weightKg.map { Fmt.number(settings.unit.fromKg($0)) } ?? ""
        case .reps: return s.reps.map(String.init) ?? ""
        case .seconds: return s.seconds.map { String(($0 / 60) * 100 + $0 % 60) } ?? ""
        case .distance: return s.distanceM.map { Fmt.number(settings.unit.fromMetres($0)) } ?? ""
        }
    }

    /// Fields that take a decimal point.
    private func isDecimal(_ k: FieldKind) -> Bool { k == .weight || k == .distance }

    func padKey(_ c: Character) {
        guard let f = pad.focus else { return }
        if c == ".", !isDecimal(f.kind) { return }
        var t = pad.replaceNext ? "" : pad.text
        if c == "." {
            if t.contains(".") { return }
            if t.isEmpty { t = "0" }
        } else {
            if let dot = t.firstIndex(of: "."), t[t.index(after: dot)...].count >= 2 { return }
            if f.kind == .reps, t.count >= 3 { return }
            if f.kind == .seconds, t.count >= 4 { return }
            if t.count >= 7 { return }
            if t == "0" { t = "" }
        }
        t.append(c)
        pad.replaceNext = false
        pad.text = t
        commitPad()
    }

    func padBackspace() {
        guard pad.focus != nil else { return }
        pad.replaceNext = false
        if !pad.text.isEmpty { pad.text.removeLast() }
        commitPad()
    }

    func padStep(_ sign: Double) {
        guard let f = pad.focus else { return }
        stepValue(f.exID, f.setID, f.kind, sign)
        pad.text = currentText(f)
        pad.replaceNext = true
    }

    func padSetRPE(_ value: Double) {
        guard let f = pad.focus else { return }
        updateSet(f.exID, f.setID) { $0.rpe = ($0.rpe == value ? nil : value) }
    }

    /// Moves to the set's next field (weight -> reps, distance -> time); on the last one it closes the pad.
    func padNext() {
        guard let f = pad.focus else { return padDone() }
        let fields = logType(ex: f.exID).fields
        guard let i = fields.firstIndex(of: f.kind), i + 1 < fields.count else { return padDone() }
        focusField(FieldRef(exID: f.exID, setID: f.setID, kind: fields[i + 1]))
    }

    /// True when the focused field is not the set's last one.
    var padHasNext: Bool {
        guard let f = pad.focus else { return false }
        let fields = logType(ex: f.exID).fields
        return fields.firstIndex(of: f.kind).map { $0 + 1 < fields.count } ?? false
    }

    func padDone() {
        pad.focus = nil
        pad.showRPE = false
    }

    private func commitPad() {
        guard let f = pad.focus else { return }
        let text = pad.text
        switch f.kind {
        case .weight:
            let kg = Double(text).map { settings.unit.toKg($0) }
            updateSet(f.exID, f.setID) { $0.weightKg = kg }
        case .reps:
            let reps = Int(text)
            updateSet(f.exID, f.setID) { $0.reps = reps }
        case .seconds:
            // Typed like a microwave: "130" is 1:30.
            let secs = Int(text).map { ($0 / 100) * 60 + $0 % 100 }
            updateSet(f.exID, f.setID) { $0.seconds = secs }
        case .distance:
            let m = Double(text).map { settings.unit.toMetres($0) }
            updateSet(f.exID, f.setID) { $0.distanceM = m }
        }
    }
}
