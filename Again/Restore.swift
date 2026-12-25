import Foundation

/// Restoring from a backup (#48): the daily copies, and the safety copies made before each restore.
/// Nothing here changes a copy that is being restored from.
extension SaveFile {
    enum BackupKind: Equatable { case daily, beforeRestore }

    /// One copy as the list shows it.
    struct Backup: Identifiable, Equatable, Sendable {
        var url: URL
        var kind: BackupKind
        var made: Date
        var content: Content
        var id: URL { url }

        enum Content: Equatable, Sendable {
            case usable(Summary)
            case unreadable, newer
        }
    }

    struct Summary: Equatable, Sendable {
        var ids: Set<UUID>
        var workouts: Int
        var latest: Date?
        /// It holds a workout that was still going on, which a restore leaves out.
        var hasUnfinished: Bool

        init(_ s: Store.Snapshot) {
            ids = Set(s.finished.map(\.id))
            workouts = s.finished.count
            latest = s.finished.map(\.start).max()
            hasUnfinished = s.active != nil || s.damaged.live != nil
        }
    }

    enum RestoreError: Error { case newer, safetyCopyWrong }

    /// The snapshot in a copy, read through `decode` for its version. Never changes or moves the file.
    static func read(_ url: URL) throws -> Store.Snapshot {
        let data = try Data(contentsOf: url)
        let version = try JSONDecoder().decode(Version.self, from: data).schemaVersion ?? 0
        guard version <= currentVersion else { throw RestoreError.newer }
        return try decode(data, from: version)
    }

    private struct Version: Decodable { var schemaVersion: Int? }

    /// Safety copies, newest first.
    func safetyCopies() -> [URL] {
        contents(of: backupsDirectory)
            .filter { $0.lastPathComponent.hasPrefix(Self.safetyPrefix) && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Daily backups and safety copies, newest first. Reads and decodes every one: not on the main thread.
    func restoreList() -> [Backup] {
        let daily = ((try? backups()) ?? []).map { ($0, BackupKind.daily) }
        return (daily + safetyCopies().map { ($0, BackupKind.beforeRestore) })
            .map { url, kind in
                let content: Backup.Content
                do { content = .usable(Summary(try Self.read(url))) }
                catch RestoreError.newer { content = .newer }
                catch { content = .unreadable }
                return Backup(url: url, kind: kind, made: Self.date(of: url, kind), content: content)
            }
            .sorted { $0.made != $1.made ? $0.made > $1.made : $0.url.lastPathComponent > $1.url.lastPathComponent }
    }

    /// When the copy was made, from its name; else when the file was last written.
    private static func date(of url: URL, _ kind: BackupKind) -> Date {
        let name = url.deletingPathExtension().lastPathComponent
        let found: Date?
        switch kind {
        case .daily:
            found = try? Date(String(name.suffix(10)), strategy: .iso8601.year().month().day())
        case .beforeRestore:
            found = try? Date(String(name.dropFirst(safetyPrefix.count)), strategy: safetyStamp)
        }
        // A day is written in UTC: at midnight it would show as the day before west of Greenwich.
        if let found { return kind == .daily ? found.addingTimeInterval(12 * 3600) : found }
        return (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private static var safetyStamp: Date.ISO8601FormatStyle {
        .iso8601.year().month().day().time(includingFractionalSeconds: true).timeSeparator(.omitted)
    }

    /// Writes all of `snap` as a new safety copy and reads it back. Throws, leaving nothing behind, when
    /// it can't be written or does not hold what it should.
    func writeSafetyCopy(_ snap: Store.Snapshot, now: Date = .now) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        var date = now
        func name() -> URL { backupsDirectory.appendingPathComponent("\(Self.safetyPrefix)\(date.formatted(Self.safetyStamp)).json") }
        var url = name()
        while fm.fileExists(atPath: url.path) {
            date.addTimeInterval(0.002)
            url = name()
        }
        let data = try JSONEncoder().encode(snap)
        try data.write(to: url, options: .atomic)
        do {
            // The bytes on disk are the ones written, and they decode to everything that went in.
            guard try Data(contentsOf: url) == data else { throw RestoreError.safetyCopyWrong }
            let back = try Self.read(url)
            guard back.finished.count == snap.finished.count, back.templates.count == snap.templates.count,
                  back.customExercises.count == snap.customExercises.count,
                  back.damaged.count == snap.damaged.count else { throw RestoreError.safetyCopyWrong }
        } catch {
            try? fm.removeItem(at: url)
            throw error
        }
        return url
    }

    /// Keeps `made` and the newest others, `safetyCopiesKept` in all.
    func pruneSafetyCopies(keeping made: URL) {
        let others = safetyCopies().filter { $0.lastPathComponent != made.lastPathComponent }
        for url in others.dropFirst(Self.safetyCopiesKept - 1) { try? FileManager.default.removeItem(at: url) }
    }
}
