import Foundation

/// The save file on disk: versioned reading, writing, and daily backups (docs/data-rules.md,
/// rules 1 and 3). Store decides when to read and write; this decides how, safely. The
/// directory is a parameter so tests can use a temporary one.
struct SaveFile: Sendable {
    /// Bump with every change to what is written: a new key (even optional), a renamed one, a new
    /// meaning. An older build that finds a newer file goes read-only instead of dropping what it
    /// doesn't know, then writing the rest back.
    /// - 0: files written before versioning (main up to December 2026). No `schemaVersion` key.
    /// - 1: same content, with `schemaVersion`.
    /// - 2: `skipped` on sets, and `live` (the place in the live workout and its rest).
    ///
    /// Damaged entries did not need a new version: they go back under the keys they came from, as they
    /// were. An older build finds in such a file what it found before, and still sets it aside whole.
    static let currentVersion = 2
    /// Daily copies of the save file kept in `Backups/`.
    static let backupsKept = 7

    let directory: URL

    var url: URL { directory.appendingPathComponent("tally.json") }
    var backupsDirectory: URL { directory.appendingPathComponent("Backups", isDirectory: true) }

    /// The app's own file in Application Support. A run with demo flags has another one next to it.
    static var standard: SaveFile {
        var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG
        if isDemo(ProcessInfo.processInfo.arguments) { dir.appendPathComponent("Demo", isDirectory: true) }
        #endif
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return SaveFile(directory: dir)
    }

    enum Loaded {
        /// No file yet (first launch).
        case missing
        /// Read and decoded, migrated to the current version.
        case loaded(Store.Snapshot)
        /// Written by a newer build. Shown, but nothing may be written in this run. Nil when this build
        /// can't read all of it.
        case newer(Store.Snapshot?, version: Int)
        /// It could not be read just now (I/O, file protection before first unlock, memory).
        /// The file is fine as far as we know: leave it alone, write nothing, try next launch.
        case unreadable(Error)
        /// It was read but is not valid: moved aside to `movedTo`, so the next save can't
        /// replace it. `movedTo` is nil when even the move failed: then write nothing.
        case corrupt(Error, movedTo: URL?)
    }

    func load(now: Date = .now) -> Loaded {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .missing }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return .unreadable(error)
        }
        do {
            let version = try JSONDecoder().decode(Header.self, from: data).schemaVersion ?? 0
            if version > Self.currentVersion {
                // An entry it can't read is not damaged here, only newer: don't show the rest as if it were all.
                let snap = try? JSONDecoder().decode(Store.Snapshot.self, from: data)
                return .newer(snap?.damaged.count == 0 ? snap : nil, version: version)
            }
            let snap = try Self.decode(data, from: version)
            return .loaded(snap)
        } catch {
            let aside = directory.appendingPathComponent("tally-unreadable-\(Self.stamp(now)).json")
            do {
                try fm.moveItem(at: url, to: aside)
                return .corrupt(error, movedTo: aside)
            } catch {
                return .corrupt(error, movedTo: nil)
            }
        }
    }

    /// The newest file that `load` moved aside, if any.
    func setAside() -> URL? {
        let all = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.lastPathComponent.hasPrefix("tally-unreadable-") }.max { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Moves a file set aside back to its place, to read it again. Never over another file.
    func putBack(_ kept: URL) -> Bool {
        (try? FileManager.default.moveItem(at: kept, to: url)) != nil
    }

    /// Decodes a file of an older or the current version. Migrations go here, oldest first, each
    /// rewriting the JSON one version up before the final decode.
    static func decode(_ data: Data, from version: Int) throws -> Store.Snapshot {
        // 0 -> 1: nothing to change; version 1 only adds `schemaVersion`.
        // 1 -> 2: nothing to change; the new keys are optional and read as nil.
        try JSONDecoder().decode(Store.Snapshot.self, from: data)
    }

    /// Atomic write (a temp file, then a rename), so a crash leaves the old or the new file whole.
    func write(_ snap: Store.Snapshot) throws {
        try JSONEncoder().encode(snap).write(to: url, options: .atomic)
    }

    /// Copies the current file to `Backups/tally-<day>.json` once a day and keeps the newest
    /// `backupsKept`, and while the file is damaged also the newest undamaged one. Call only while the file is known to be good, off the main thread.
    func backUpIfNeeded(now: Date = .now) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        try fm.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        let today = backupsDirectory.appendingPathComponent("tally-\(Self.day(now)).json")
        // Only with a new copy: the rest can mean reading every backup, and leaving the app waits for it.
        guard !fm.fileExists(atPath: today.path) else { return }
        try fm.copyItem(at: url, to: today)
        let all = try backups()
        guard all.count > Self.backupsKept else { return }
        var keep = Set(all.prefix(Self.backupsKept))
        // While something in the file is damaged, the newest copy from before may be the only good one. One
        // that can't be read just now may be it.
        if Self.isWhole(url) != true {
            for b in all {
                let whole = Self.isWhole(b)
                if whole != false { keep.insert(b) }
                if whole == true { break }
            }
        }
        for b in all where !keep.contains(b) { try? fm.removeItem(at: b) }
    }

    /// Whether nothing in the file is damaged; nil when it can't be read just now.
    private static func isWhole(_ url: URL) -> Bool? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let snap = try? JSONDecoder().decode(Store.Snapshot.self, from: data) else { return false }
        return snap.schemaVersion <= currentVersion && snap.isWhole
    }

    /// Daily backups, newest first.
    func backups() throws -> [URL] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: backupsDirectory.path) else { return [] }
        return try fm.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("tally-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private struct Header: Decodable { var schemaVersion: Int? }

    private static func day(_ d: Date) -> String {
        d.formatted(.iso8601.year().month().day())
    }

    private static func stamp(_ d: Date) -> String {
        d.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
    }
}
