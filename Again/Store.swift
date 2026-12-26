import Foundation
import Observation
import UIKit
import os

enum AppTab: String { case workout, history, progress }

@Observable @MainActor
final class Store {
    var finished: [Workout] = [] { didSet { statsCache = nil; recordCache = nil; finishedVersion &+= 1; setNeedsSave() } }
    var active: Workout? { didSet { setNeedsSave() } }
    var settings = Settings() {
        didSet {
            // Another rest length, or Off: what the last one said is old.
            if settings.restSeconds != oldValue.restSeconds { rest.dismissOver() }
            setNeedsSave()
        }
    }
    var templates: [Template] = [] { didSet { setNeedsSave() } }
    // Log types come from custom exercises, so the derived history does too.
    var customExercises: [ExerciseInfo] = [] { didSet { statsCache = nil; recordCache = nil; customVersion &+= 1; setNeedsSave() } }
    /// Set when the save file could not be written, or is from a newer app; shown once as an alert.
    var storageProblem: String?
    /// The save file could not be opened: nothing is shown or written until the user decides (E12, S16).
    private(set) var recovery: Recovery?
    /// Why nothing can be saved in this run; nil when saving works.
    var readOnlyReason: String? {
        guard saveDisabled else { return nil }
        return recovery == nil || recovery == .newer
            ? "Your data is from a newer version of the app. Nothing can be saved until you update it."
            : "Your saved workouts could not be opened. Nothing can be saved until they are."
    }

    enum Recovery: Equatable {
        /// It could not be read just now; it lies where it was.
        case unreadable
        /// It was read but makes no sense. `kept` is where it was moved; nil when even that failed.
        case damaged(kept: URL?)
        /// A newer app wrote it in a form this one can't read; it lies where it was.
        case newer
    }
    /// What the save file holds that can't be read: never shown or used, but written back unchanged with
    /// every save and export.
    private(set) var damaged = Damaged()
    /// The last write failed, so the latest changes are only on screen. Stays until a write succeeds.
    private(set) var notSaved = false
    /// `retrySave` is under way.
    private(set) var retrying = false
    /// The workout just finished, shown in the summary sheet.
    var summary: Workout?
    /// The question on screen about ending the live workout (not persisted).
    var ending: EndingRequest?
    /// A disk-first change is being written; memory follows once it is on disk.
    var committing: Bool { pendingCommit != nil }
    /// The disk-first change being written, and those waiting for their turn, oldest first.
    @ObservationIgnored private var pendingCommit: PendingCommit?
    @ObservationIgnored private var waitingCommits: [PendingCommit] = []

    /// What a disk-first change writes, and the same change in memory for once that is on disk.
    private struct CommitPlan {
        var next: Snapshot
        /// Instead of just writing `next`: what else has to happen around that write, on the writer.
        /// `main` writes it.
        var around: (@Sendable (_ main: () throws -> Void) throws -> Void)? = nil
        var apply: () -> Void
    }

    private final class PendingCommit: @unchecked Sendable {
        /// Asked when its turn comes, on the memory of that moment; nil calls it off.
        let prepare: () -> CommitPlan?
        let done: CheckedContinuation<Bool, Never>
        var apply: () -> Void = {}
        /// Something was still unsaved when the write began.
        var hadChanges = false
        /// Its place among all writes, see `writeEnded`.
        var number = 0
        /// Set on the writer; read only after the write is over.
        var error: Error?
        init(prepare: @escaping () -> CommitPlan?, done: CheckedContinuation<Bool, Never>) { self.prepare = prepare; self.done = done }
    }
    /// The exercise being worked on, and the set to do next when it isn't simply the first one
    /// left. Saved with the live workout, so a restart comes back to the same place.
    var selectedExerciseID: UUID? { didSet { if selectedExerciseID != oldValue { setNeedsSave() } } }
    var pickedSet: SetRef? { didSet { if pickedSet != oldValue { setNeedsSave() } } }
    /// A workout from an earlier run was found at launch: ask whether to go on with it (E05).
    var offerResume = false
    /// A pushed page fills the Train tab (a template's preview): no tab bar under it.
    var trainPageOpen = false
    /// The same for the History tab (a workout's page).
    var historyPageOpen = false
    /// Selected tab (not persisted).
    var tab: AppTab = .workout
    /// The live workout is folded into the bar above the tabs (not persisted).
    var workoutMinimized = false

    let rest = RestTimer()
    /// Where the rest length of each exercise is kept (`RestLength`).
    @ObservationIgnored var restDefaults = UserDefaults.standard
    /// Counts lengths picked under the rest row, so the chips redraw.
    var restChoices = 0
    /// A rest to show: one that runs, or one that ran out.
    var showsRest: Bool { active != nil && (rest.isActive || rest.isOver && settings.restSeconds > 0) }

    @ObservationIgnored private var loading = false
    /// Changes not yet handed to the writer.
    @ObservationIgnored private var needsSave = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Writes begun, and the latest one whose result is known.
    @ObservationIgnored private var writes = 0
    @ObservationIgnored private var lastResult = 0
    /// True while the save file exists but cannot be used: nothing is written until it can.
    @ObservationIgnored private var saveDisabled = false
    /// The save file exists but could not be read (phone not yet unlocked, I/O error). It is left
    /// untouched, and loading is tried again when protected data becomes available or the app
    /// becomes active.
    @ObservationIgnored private var readFailed = false
    /// Encodes and writes off the main thread, one snapshot at a time, in order.
    static let writer = DispatchQueue(label: "again.store.writer", qos: .utility)
    private nonisolated static let log = Logger(subsystem: "app.again", category: "store")
    @ObservationIgnored var statsCache: HistoryStats?
    /// Bumped with every change to `finished`, so caches keyed by `historyVersion` notice an edit as well as an add.
    @ObservationIgnored private var finishedVersion = 0
    @ObservationIgnored private var customVersion = 0
    @ObservationIgnored var recordCache: RecordIndex?
    /// Changes whenever anything derived from history may change (a finished workout added, edited
    /// or removed, or a custom exercise changed). Key caches by this, never by `finished.count`.
    var historyVersion: Int { finishedVersion &* 31 &+ customVersion }

    /// The whole save file (`again.json`). Internal so tests can read and write it.
    struct Snapshot: Codable {
        /// See `SaveFile.currentVersion`. Files from before versioning have none and read as 0.
        var schemaVersion = SaveFile.currentVersion
        var finished: [Workout]
        var active: Workout?
        var settings: Settings
        var templates: [Template] = []
        var customExercises: [ExerciseInfo] = []
        /// Where the live workout stands. Version 2; nil in older files and without one.
        var live: LiveState?
        var damaged = Damaged()
        /// Nothing in it is damaged, not even a detail the user isn't told about.
        var isWhole: Bool { damaged == Damaged() && settings.isWhole && customExercises.allSatisfy { $0.raw == nil } }

        private enum CodingKeys: String, CodingKey {
            case schemaVersion, finished, active, settings, templates, customExercises, live
        }

        init(finished: [Workout], active: Workout?, settings: Settings,
             templates: [Template], customExercises: [ExerciseInfo], live: LiveState? = nil) {
            self.live = live
            self.finished = finished; self.active = active; self.settings = settings
            self.templates = templates; self.customExercises = customExercises
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 0
            // Every build has written this key, even when empty: without it the file is damaged, and
            // reading it as an empty history would let the next save write that.
            // One by one: a damaged workout must not cost the others (data rule 1).
            finished = Array(try c.decode([SavedEntry<Workout>].self, forKey: .finished), damaged: &damaged.workouts)
            switch try c.decodeIfPresent(SavedEntry<Workout>.self, forKey: .active) {
            case .fine(let w): active = w
            case .damaged(let raw): damaged.live = raw
            case nil: break
            }
            settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
            templates = try Self.list(c, .templates, &damaged.templates)
            customExercises = try Self.list(c, .customExercises, &damaged.exercises)
            // A place that can't be read is only a place: never a reason to refuse the file.
            live = try? c.decodeIfPresent(LiveState.self, forKey: .live)
        }

        /// Templates or exercises. When they aren't a list, that is one damaged entry: no reason to keep
        /// the history from the user, as it is when `finished` itself is missing.
        private static func list<T: Decodable>(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys,
                                               _ damaged: inout [JSONValue]) throws -> [T] {
            if let all = c.lenient([SavedEntry<T>].self, key) { return Array(all, damaged: &damaged) }
            if let raw = try c.decodeIfPresent(JSONValue.self, forKey: key) { damaged.append(raw) }
            return []
        }

        private static func write<T: Encodable>(_ fine: [T], _ damaged: [JSONValue], to all: inout UnkeyedEncodingContainer) throws {
            for v in fine { try all.encode(v) }
            for raw in damaged { try all.encode(raw) }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(schemaVersion, forKey: .schemaVersion)
            var all = c.nestedUnkeyedContainer(forKey: .finished)
            try Self.write(finished, damaged.workouts, to: &all)
            if let active {
                try c.encode(active, forKey: .active)
                if let live = damaged.live { try all.encode(live) }
            } else {
                try c.encodeIfPresent(damaged.live, forKey: .active)
            }
            try c.encode(settings, forKey: .settings)
            all = c.nestedUnkeyedContainer(forKey: .templates)
            try Self.write(templates, damaged.templates, to: &all)
            all = c.nestedUnkeyedContainer(forKey: .customExercises)
            try Self.write(customExercises, damaged.exercises, to: &all)
            try c.encodeIfPresent(live, forKey: .live)
        }
    }

    /// The place in the live workout and its rest, so neither is lost with the app.
    struct LiveState: Codable, Equatable {
        var exerciseID: UUID?
        var set: SetRef?
        var rest: RestTimer.Saved?
    }

    @ObservationIgnored let file: SaveFile

    init(file: SaveFile = .standard) {
        #if DEBUG
        self.file = SaveFile.broken(ProcessInfo.processInfo.arguments) ?? file
        #else
        self.file = file
        #endif
        load()
        rest.onChange = { [weak self] in self?.setNeedsSave() }
        // Leaving the app is the last safe moment: write whatever is pending before suspension.
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.flushSave() }
            }
        }
        // A launch before the phone's first unlock cannot read the file; try again once it can.
        for name in [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.retryLoad()
                    // The app can stay in memory for days, and each of them needs its copy.
                    self?.backUp()
                }
            }
        }
    }

    // MARK: Persistence

    private func load() {
        // Before anything reads or writes: an older build's file gets the current name.
        file.carryOver()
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
        if let i = args.firstIndex(of: "-failSaves"), i + 1 < args.count { failCommits = Int(args[i + 1]) ?? 0 }
        if let i = args.firstIndex(of: "-failWrites"), i + 1 < args.count { failWrites = Int(args[i + 1]) ?? 0 }
        if let i = args.firstIndex(of: "-failReads"), i + 1 < args.count, failReads < 0 { failReads = Int(args[i + 1]) ?? 0 }
        if args.contains("-noSeed") {
            try? FileManager.default.removeItem(at: file.url)
            demoArguments(args)
            if args.contains("-addSampleData") { addSampleData() }
            return
        }
        if let i = args.firstIndex(of: "-atlas"), i + 1 < args.count {
            atlasDemo(args[i + 1])
            demoArguments(args)
            return
        }
        if args.contains("-demoData") {
            seed()
            demoArguments(args)
            return
        }
        #endif
        let file = file
        var found = file.load()
        #if DEBUG
        if failReads > 0 { failReads -= 1; found = .unreadable(CocoaError(.fileReadNoPermission)) }
        #endif
        // Set aside in an earlier run and never answered for: still not a first launch.
        if case .missing = found, let kept = file.setAside() { found = .corrupt(CocoaError(.fileReadCorruptFile), movedTo: kept) }
        switch found {
        case .missing:
            #if DEBUG
            // Only a demo run: made-up workouts never go into the real file unasked.
            if SaveFile.isDemo(args) { seed() }
            #endif
        case .loaded(let snap):
            adopt(snap)
            if active != nil {
                offerResume = true
                workoutMinimized = true
            }
            changed = false
            if !snap.isWhole {
                Self.log.error("damaged data kept as it is, \(snap.damaged.count) whole entries")
            }
            backUp()
        case .newer(let snap, let version):
            // Written by a newer build: writing it back would drop what this build doesn't know.
            Self.log.error("save file version \(version) is newer than \(SaveFile.currentVersion)")
            saveDisabled = true
            changed = false
            guard let snap else {
                recovery = .newer
                break
            }
            adopt(snap)
            storageProblem = "Your workout data was saved by a newer version of the app. It is shown here, but nothing you change will be saved until you update the app."
        case .unreadable(let error):
            // The file is probably fine (file protection, memory): leave it alone; `retryLoad` tries again.
            Self.log.error("load failed (read): \(String(describing: error), privacy: .public)")
            readFailed = true
            saveDisabled = true
            changed = false
            recovery = .unreadable
        case .corrupt(let error, let movedTo):
            // The unreadable file is under another name now, so no save can replace the only copy of
            // the history. Nothing is written until the user chooses to start empty.
            Self.log.error("load failed (decode): \(String(describing: error), privacy: .public)")
            saveDisabled = true
            changed = false
            recovery = .damaged(kept: movedTo)
        }
        #if DEBUG
        demoArguments(args)
        // Screenshot and demo flags may have changed the state just loaded.
        if SaveFile.isDemo(args) { changed = true }
        if args.contains("-addSampleData"), !hasSampleData { addSampleData() }
        #endif
    }

    /// A daily copy of the file, the newest kept (#48). Off the main thread, in turn with the writes.
    private func backUp() {
        guard !saveDisabled else { return }
        let file = file
        Self.writer.async {
            do { try file.backUpIfNeeded() } catch {
                Self.log.error("backup failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Loads again after a read failure. On success the file's contents replace whatever is on
    /// screen (none of it was saved) and saving resumes.
    private func retryLoad() {
        guard readFailed else { return }
        reload()
    }

    /// Reads the save file again (E12, Retry). Only a file that reads well makes the store writable.
    func reload() {
        guard let was = recovery else { return }
        if case .damaged(let kept?) = was, !file.putBack(kept) { return }
        readFailed = false
        saveDisabled = false
        recovery = nil
        load()
    }

    /// The file that could not be opened, for the share sheet; nil when it can't be read at all.
    var originalFile: URL? {
        guard let recovery else { return nil }
        var url = file.url
        if case .damaged(let kept?) = recovery { url = kept }
        return (try? Data(contentsOf: url, options: .mappedIfSafe)) == nil ? nil : url
    }

    /// Goes on without the damaged file, which stays on the phone under its other name.
    func startEmpty() {
        guard case .damaged(_?) = recovery else { return }
        recovery = nil
        saveDisabled = false
        setNeedsSave()
        flushSave()
    }

    private func adopt(_ snap: Snapshot) {
        damaged = snap.damaged
        finished = snap.finished
        active = snap.active
        settings = snap.settings
        templates = snap.templates
        customExercises = snap.customExercises
        guard let w = snap.active, let live = snap.live else { return }
        if w.exercises.contains(where: { $0.id == live.exerciseID }) { selectedExerciseID = live.exerciseID }
        if let r = live.set, set(r.exID, r.setID)?.isToDo == true { pickedSet = r }
        rest.restore(live.rest, orOver: true)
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
        // Don't leave with half of it done: let the write land and bring memory up to date here (the
        // writer's own call comes too late). That starts the next one waiting, so go on until none is left.
        while wait, let pendingCommit {
            Self.writer.sync {}
            settle(pendingCommit)
        }
        saveTask?.cancel()
        saveTask = nil
        writeSnapshot(wait: wait)
    }

    private func writeSnapshot(wait: Bool) {
        // Memory is still as it was before the commit; written now it would land on top of it.
        // `needsSave` stays set and `settle` saves.
        guard !committing else { return }
        guard needsSave, !saveDisabled else {
            if wait { Self.writer.sync {} }
            return
        }
        needsSave = false
        // Copying the snapshot is cheap (copy-on-write arrays); the encode is the slow part.
        let snap = snapshot
        let file = file
        writes += 1
        let number = writes
        var fails = false
        #if DEBUG
        if failWrites > 0 { failWrites -= 1; fails = true }
        #endif
        let work: @Sendable () -> Void = { [weak self, fails] in
            var failed = false
            do {
                if fails { throw CocoaError(.fileWriteOutOfSpace) }
                try file.write(snap)
            } catch {
                Self.log.error("save failed: \(String(describing: error), privacy: .public)")
                failed = true
            }
            Task { @MainActor [weak self, failed] in self?.writeEnded(number, failed: failed) }
        }
        if wait { Self.writer.sync(execute: work) } else { Self.writer.async(execute: work) }
    }

    /// A failed write stays pending and is tried again with the next change. `notSaved` shows it until
    /// a write succeeds; the alert comes only with the first failure, so training isn't interrupted each time.
    private func writeEnded(_ number: Int, failed: Bool) {
        // Every write holds all there is, so an older one that reports late says nothing any more.
        guard number > lastResult else { return }
        lastResult = number
        guard failed else {
            if notSaved { notSaved = false }
            return
        }
        needsSave = true
        guard !notSaved else { return }
        notSaved = true
        // The ending sheet reports its own failure.
        if ending == nil { storageProblem = Self.writeProblem }
    }

    private static let writeProblem = "Your latest changes could not be saved. Check that the phone has free space."

    /// Writes everything now, whatever is pending, and says so when it fails again.
    func retrySave() async {
        guard !retrying else { return }
        retrying = true
        let ok = await commit { CommitPlan(next: self.snapshot) {} }
        retrying = false
        if !ok { storageProblem = Self.writeProblem }
    }

    #if DEBUG
    /// Makes the next writes of `commit` fail (-failSaves 1), to look at the failure sheet.
    @ObservationIgnored var failCommits = 0
    /// The same for the ordinary writes in between (-failWrites 2), to look at "not saved".
    @ObservationIgnored var failWrites = 0
    /// Makes the writes of `commit` take this long, so a test can change things meanwhile.
    @ObservationIgnored var commitDelay: TimeInterval = 0
    /// Makes the next reads of the save file fail (-failReads 3), to look at E12. Below zero: not set yet.
    @ObservationIgnored var failReads = -1
    #endif

    /// Writes a whole new state and reports whether it is on disk. Only then memory gets the same
    /// change, so a failed write loses nothing. One at a time, in order: `prepare` runs when its turn
    /// comes, so check there what the change relies on; it returns nil when that no longer holds.
    /// Other changes made meanwhile are saved afterwards.
    private func commit(_ prepare: @escaping () -> CommitPlan?) async -> Bool {
        guard !saveDisabled else { return false }
        return await withCheckedContinuation { done in
            waitingCommits.append(PendingCommit(prepare: prepare, done: done))
            startNextCommit()
        }
    }

    private func startNextCommit() {
        while pendingCommit == nil, !waitingCommits.isEmpty {
            let c = waitingCommits.removeFirst()
            if let plan = c.prepare() { write(plan, for: c) } else { c.done.resume(returning: false) }
        }
    }

    private func write(_ plan: CommitPlan, for c: PendingCommit) {
        pendingCommit = c
        c.apply = plan.apply
        c.hadChanges = needsSave
        writes += 1
        c.number = writes
        // The plan holds every pending change, so the coalesced save has nothing left to do.
        saveTask?.cancel()
        saveTask = nil
        needsSave = false
        var fails = false
        #if DEBUG
        if failCommits > 0 { failCommits -= 1; fails = true }
        let delay = commitDelay
        #else
        let delay: TimeInterval = 0
        #endif
        let file = file, next = plan.next, around = plan.around
        // Somebody is waiting for this one: ahead of the background priority of the rest.
        Self.writer.async(qos: .userInitiated, flags: .enforceQoS) { [fails] in
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            let main = { () throws -> Void in
                if fails { throw CocoaError(.fileWriteOutOfSpace) }
                try file.write(next)
            }
            do {
                if let around { try around(main) } else { try main() }
            } catch {
                c.error = error
            }
            Task { @MainActor in self.settle(c) }
        }
    }

    /// Ends a commit whose write is over, once: memory follows the disk, then the next one waiting
    /// starts from there. Without one, whatever else is unsaved is written.
    private func settle(_ c: PendingCommit) {
        guard pendingCommit === c else { return }
        pendingCommit = nil
        if let error = c.error {
            Self.log.error("commit failed: \(String(describing: error), privacy: .public)")
            if c.hadChanges { needsSave = true }
        } else {
            writeEnded(c.number, failed: false)
            publish(c.apply)
        }
        c.done.resume(returning: c.error == nil)
        startNextCommit()
        if needsSave, !committing { flushSave(wait: false) }
    }

    /// Changes memory to match what `commit` just wrote, without marking it for saving again.
    private func publish(_ change: () -> Void) {
        let was = loading
        loading = true
        change()
        loading = was
    }

    /// Everything that is saved, as it stands.
    var snapshot: Snapshot {
        var s = Snapshot(finished: finished, active: active, settings: settings,
                         templates: templates, customExercises: customExercises,
                         live: active == nil ? nil : LiveState(exerciseID: selectedExerciseID, set: pickedSet, rest: rest.saved))
        s.damaged = damaged
        return s
    }

    /// Changes history, templates or settings, disk first. False when the write failed: nothing changed.
    /// `edit` runs twice (the file, then memory), so make anything random before calling this.
    func change(_ edit: @escaping (inout Snapshot) -> Void) async -> Bool {
        await commit {
            var next = self.snapshot
            edit(&next)
            return CommitPlan(next: next) {
                // On what is in memory now: something else may have changed during the write.
                var now = self.snapshot
                edit(&now)
                if self.finished != now.finished { self.finished = now.finished }
                if self.templates != now.templates { self.templates = now.templates }
                if self.settings != now.settings { self.settings = now.settings }
            }
        }
    }

    /// Changes settings, disk first. When nothing can be saved (`readOnlyReason`) they still change,
    /// for this run only.
    func changeSettings(_ edit: @escaping (inout Settings) -> Void) async -> Bool {
        guard readOnlyReason == nil else {
            edit(&settings)
            return true
        }
        return await change { edit(&$0.settings) }
    }

    // MARK: Your exercises and restore

    /// The last rename, for what holds an exercise's name in view state.
    private(set) var renamed: Renamed?

    /// Renames one of the owner's exercises everywhere in one write. Checked again when its turn comes.
    /// False when nothing changed: the write failed, or the name can't be used by then.
    func renameExercise(_ old: String, to new: String, defaults: UserDefaults = .standard) async -> Bool {
        let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let current = ownExercise(old) else { return false }
        if current.name == new { return true }
        var move: (from: String, to: String)?
        let ok = await commit {
            guard let e = self.ownExercise(old), self.renameProblem(e.name, to: new, used: self.namesInUse(besides: e.name)) == nil
            else { return nil }
            move = (self.exerciseKey(e.name), ExerciseKey.of(new, custom: [new.lowercased()]))
            let was = e.name
            var next = self.snapshot
            Self.rename(&next, was, to: new)
            return CommitPlan(next: next) {
                // On what is in memory now: something else may have changed during the write.
                var now = self.snapshot
                let mine = Self.means(was, now.customExercises)
                Self.rename(&now, was, to: new)
                self.take(now)
                // The question about replacing the live workout holds names too.
                if case .replace(let name, var items)? = self.ending {
                    for i in items.indices where mine(items[i].exerciseName) { items[i].exerciseName = new }
                    self.ending = .replace(name: name, items: items)
                }
                if let move { self.renamed = Renamed(from: move.from, to: new, number: (self.renamed?.number ?? 0) + 1) }
            }
        }
        if ok, let move, move.from != move.to {
            for unit in WeightUnit.allCases {
                let from = BarChoice.key(move.from, unit), to = BarChoice.key(move.to, unit)
                if let bar = defaults.object(forKey: from) { defaults.set(bar, forKey: to) } else { defaults.removeObject(forKey: to) }
                defaults.removeObject(forKey: from)
            }
            let from = RestLength.key(move.from), to = RestLength.key(move.to)
            if let s = defaults.object(forKey: from) { defaults.set(s, forKey: to) } else { defaults.removeObject(forKey: to) }
            defaults.removeObject(forKey: from)
        }
        return ok
    }

    /// Takes one of the owner's exercises out of use. Unused it is deleted; used anywhere it is only
    /// hidden, because its log type decides how its sets read. No workout or template changes.
    func removeExercise(named name: String) async -> Bool {
        await commit {
            guard self.ownExercise(name) != nil else { return nil }
            var next = self.snapshot
            Self.remove(&next, name)
            let n = Self.ownNames(one: name)
            let kept = next.customExercises.contains { Self.ownNames(one: $0.name) == n }
            return CommitPlan(next: next) {
                var now = self.snapshot
                // Used by now (during the write) means hidden, not deleted; that change is saved after.
                if kept || Self.isUsed(name, in: now) {
                    for i in now.customExercises.indices where Self.ownNames(one: now.customExercises[i].name) == n {
                        now.customExercises[i].setHidden(true)
                    }
                } else {
                    now.customExercises.removeAll { Self.ownNames(one: $0.name) == n }
                }
                self.take(now)
            }
        }
    }

    func bringBackExercise(named name: String) async -> Bool {
        await changeCustomExercises(when: { self.ownExercise(name) != nil }) { all in
            for i in all.indices where Self.ownNames(one: all[i].name) == Self.ownNames(one: name) { all[i].setHidden(false) }
        }
    }

    /// Puts a change of names or exercises into memory.
    private func take(_ s: Snapshot) {
        if finished != s.finished { finished = s.finished }
        if active != s.active { active = s.active }
        if templates != s.templates { templates = s.templates }
        if customExercises != s.customExercises { customExercises = s.customExercises }
    }

    enum RestoreResult: Equatable { case restored, failed, refused(String) }

    /// Why a restore can't be done now; nil when it can.
    var restoreRefusal: String? {
        readOnlyReason ?? (active != nil ? "Finish or discard your current workout first." : nil)
    }

    /// Replaces workouts, templates and own exercises with the backup's; settings stay. A safety copy of
    /// everything as it is now is written and read back first, or nothing happens.
    func restore(_ backup: Snapshot) async -> RestoreResult {
        if let why = restoreRefusal { return .refused(why) }
        let file = file
        let ok = await commit {
            guard self.restoreRefusal == nil else { return nil }
            let before = self.snapshot
            var next = Snapshot(finished: backup.finished, active: nil, settings: self.settings,
                                templates: backup.templates, customExercises: backup.customExercises)
            // There is no live workout after a restore, so an unreadable one goes among the workouts, as
            // Snapshot.encode puts it: left out, restoring a safety copy would lose it.
            next.damaged = Damaged(workouts: backup.damaged.workouts + [backup.damaged.live].compactMap { $0 },
                                   templates: backup.damaged.templates, exercises: backup.damaged.exercises)
            var plan = CommitPlan(next: next) {
                // A workout started during the write stays.
                if self.active == nil {
                    self.selectedExerciseID = nil
                    self.pickedSet = nil
                    self.rest.skip()
                }
                self.ending = nil
                self.damaged = next.damaged
                self.finished = next.finished
                self.templates = next.templates
                self.customExercises = next.customExercises
            }
            plan.around = { main in
                let copy = try file.writeSafetyCopy(before)
                do { try main() } catch {
                    // Nothing changed, so this copy holds nothing new; kept, retries would push out real ones.
                    try? FileManager.default.removeItem(at: copy)
                    throw error
                }
                file.pruneSafetyCopies(keeping: copy)
            }
            return plan
        }
        if ok { return .restored }
        return restoreRefusal.map { .refused($0) } ?? .failed
    }

    // MARK: Lookup

    func exercise(_ exID: UUID) -> ExerciseEntry? {
        active?.exercises.first { $0.id == exID }
    }

    func set(_ exID: UUID, _ setID: UUID) -> SetEntry? {
        exercise(exID)?.sets.first { $0.id == setID }
    }

    /// "Last time" for an exercise of the live workout: the same answer History gives once it is finished.
    func lastSets(for name: String) -> [SetEntry] {
        active.map { earlierSets(name, before: $0) } ?? []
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

    // MARK: Mutations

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
        let type = logType(ex: exID)
        var nowDone = false
        updateSet(exID, setID) { s in
            if s.done {
                s.done = false
            } else {
                var filled = s
                if filled.weightKg == nil { filled.weightKg = sug.weightKg }
                if filled.reps == nil { filled.reps = sug.reps }
                if filled.seconds == nil { filled.seconds = sug.seconds }
                if filled.distanceM == nil { filled.distanceM = sug.distanceM }
                // A set with no reps (or no time) is not a set: leave it to do (data rule 10).
                guard Lift.isLoggable(filled, type) else { return }
                s = filled
                s.done = true
                s.skipped = nil
                s.loggedAt = .now
                nowDone = true
            }
        }
        return nowDone
    }

    /// One more set with the values the last one shows. Never its mark, time or RPE.
    func addSet(_ exID: UUID) {
        guard let ex = exercise(exID) else { return }
        var new = SetEntry()
        if let i = ex.sets.indices.last {
            let above = LiveHistoryCache.shown(ex, i, last: lastSets(for: ex.name))
            for f in logType(ex.name).fields {
                switch f {
                case .weight: new.weightKg = above.weightKg
                case .reps: new.reps = above.reps
                case .seconds: new.seconds = above.seconds
                case .distance: new.distanceM = above.distanceM
                }
            }
        }
        updateExercise(exID) { $0.sets.append(new) }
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
        return w.exercises.first { $0.sets.contains(where: \.isToDo) } ?? w.exercises.first
    }

    /// The exercise to go to next: the first after this one with sets left, in list order, wrapping round.
    func upNext(after id: UUID?, in w: Workout) -> UUID? {
        guard let id, let i = w.exercises.firstIndex(where: { $0.id == id }) else { return nil }
        return (w.exercises[(i + 1)...] + w.exercises[..<i]).first { $0.sets.contains(where: \.isToDo) }?.id
    }

    /// The set to do next: the one picked, else the first left in the exercise being worked on.
    func nextSet(in w: Workout) -> SetRef? {
        guard let ex = focusExercise(w) else { return nil }
        if let p = pickedSet, p.exID == ex.id, ex.sets.contains(where: { $0.id == p.setID && $0.isToDo }) { return p }
        return ex.sets.first(where: \.isToDo).map { SetRef(exID: ex.id, setID: $0.id) }
    }

    /// The exercise being worked on: the selected one while it has sets left, else the one to
    /// do next (`upNext`), else the first with sets left.
    func focusExercise(_ w: Workout) -> ExerciseEntry? {
        let sel = currentExercise(in: w)
        if let sel, sel.sets.contains(where: \.isToDo) { return sel }
        if let id = upNext(after: sel?.id, in: w), let e = w.exercises.first(where: { $0.id == id }) { return e }
        return w.exercises.first { $0.sets.contains(where: \.isToDo) }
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
        rest.skip()
        selectedExerciseID = nil
        pickedSet = nil
        active = Self.fresh(name, items)
        resumeWorkout()
        flushSave(wait: false)
    }

    private static func fresh(_ name: String, _ items: [(String, Int)]) -> Workout {
        var w = Workout(name: name, start: .now)
        w.exercises = items.map { n, c in ExerciseEntry(name: n, sets: (0..<max(1, c)).map { _ in SetEntry() }) }
        return w
    }

    /// Starts this one, or asks first when another workout is under way (E06).
    func beginOrAsk(name: String, items: [(String, Int)]) {
        if active == nil {
            begin(name: name, items: items)
        } else if ending == nil {
            ending = .replace(name: name, items: items.map { TemplateItem(exerciseName: $0.0, sets: max(1, $0.1)) })
        }
    }

    /// Swaps the live workout for a new one in one write. False when it failed, or when another workout
    /// than the one asked about is live by then: that one is still there.
    func replace(name: String, items: [TemplateItem]) async -> Bool {
        let w = Self.fresh(name, items.map { ($0.exerciseName, $0.sets) })
        if saveDisabled {
            publish { setActive(w) }
        } else {
            let old = active?.id
            let ok = await commit {
                guard self.active == nil || self.active?.id == old else { return nil }
                return self.planActive(w)
            }
            guard ok else { return false }
        }
        resumeWorkout()
        return true
    }

    /// Another live workout, or none: the place and the rest belonged to the old one.
    private func setActive(_ w: Workout?) {
        active = w
        selectedExerciseID = nil
        pickedSet = nil
        rest.skip()
    }

    private func planActive(_ w: Workout?) -> CommitPlan {
        var next = snapshot
        next.active = w
        next.live = nil
        return CommitPlan(next: next) { self.setActive(w) }
    }

    /// Shows the live workout full screen.
    func resumeWorkout() {
        workoutMinimized = false
        tab = .workout
    }

    func start(_ t: Template) {
        beginOrAsk(name: t.name, items: t.items.map { ($0.exerciseName, $0.sets) })
    }

    func repeatWorkout(_ w: Workout) {
        beginOrAsk(name: w.name, items: w.exercises.map { ($0.name, $0.sets.count) })
    }

    /// Changes the templates, disk first. `when` is asked once it is this change's turn; false when it
    /// says no or the write failed.
    func changeTemplates(when: @escaping () -> Bool = { true }, _ change: @escaping (inout [Template]) -> Void) async -> Bool {
        await commit(\.templates, \.templates, when, change)
    }

    /// The same for the finished workouts; the live workout and its rest are left alone.
    func changeFinished(when: @escaping () -> Bool = { true }, _ change: @escaping (inout [Workout]) -> Void) async -> Bool {
        await commit(\.finished, \.finished, when, change)
    }

    /// And for the owner's own exercises.
    func changeCustomExercises(when: @escaping () -> Bool = { true }, _ change: @escaping (inout [ExerciseInfo]) -> Void) async -> Bool {
        await commit(\.customExercises, \.customExercises, when, change)
    }

    private func commit<T>(_ saved: WritableKeyPath<Snapshot, T>, _ memory: ReferenceWritableKeyPath<Store, T>,
                           _ when: @escaping () -> Bool, _ change: @escaping (inout T) -> Void) async -> Bool {
        await commit {
            guard when() else { return nil }
            var next = self.snapshot
            change(&next[keyPath: saved])
            return CommitPlan(next: next) { change(&self[keyPath: memory]) }
        }
    }

    /// Drops the live workout, on disk first. False when that failed: the workout is still there.
    func discard() async -> Bool {
        guard let id = active?.id else { return true }
        // Read-only run: the file is never touched, so there is only the copy on screen to drop.
        if saveDisabled {
            publish { setActive(nil) }
            return true
        }
        let ok = await commit { self.active?.id == id ? self.planActive(nil) : nil }
        // Finished or discarded while this waited: nothing left to drop.
        return ok || active?.id != id
    }

    /// Saves the logged sets of the live workout as history, in one write with the live workout gone.
    /// Nil when nothing is logged or the write failed: the workout, its rest and its place stay.
    func finish() async -> Workout? {
        guard let id = active?.id else { return nil }
        let end = Date.now
        var saved: Workout?
        let ok = await commit {
            guard let live = self.active, live.id == id, live.loggedSetCount > 0 else { return nil }
            let w = live.finishedCopy(at: end)
            saved = w
            // By id: a retry never adds the same workout twice.
            let add = { (all: inout [Workout]) in all = all.filter { $0.id != id } + [w] }
            var next = self.snapshot
            next.active = nil
            next.live = nil
            add(&next.finished)
            return CommitPlan(next: next) {
                add(&self.finished)
                self.setActive(nil)
            }
        }
        if ok { return saved }
        // A second Finish that had to wait for the first: it is saved, not failed.
        return active?.id == id ? nil : workout(id)
    }

    /// Stops the rest timer if it points at a set about to disappear.
    private func releaseSet(_ setID: UUID) {
        rest.stopIfAnchored(setID)
    }
}

/// Why the ending sheet is open.
enum EndingRequest: Identifiable {
    case finish, discard
    /// Another workout was started: the live one goes only if the user says so.
    case replace(name: String, items: [TemplateItem])

    var id: String {
        switch self {
        case .finish: "finish"
        case .discard: "discard"
        case .replace(let name, _): "replace \(name)"
        }
    }
}
