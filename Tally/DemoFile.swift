#if DEBUG
import Foundation

extension SaveFile {
    /// Any launch flag of ours. Such a run may empty, fill or change its file, so `standard` gives it one
    /// of its own (#63). Counting every flag but the system's keeps a new one safe without a list.
    static func isDemo(_ args: [String]) -> Bool {
        args.dropFirst().contains { a in
            a.hasPrefix("-") && a.dropFirst().first?.isLetter == true
                && !["-NS", "-Apple", "-com.apple."].contains { a.hasPrefix($0) }
        }
    }

    /// Files that can't be opened, or not all of them, each in a new folder: -corruptFile, -newerFile,
    /// -damagedWorkouts 2, -damagedTemplates 1, -damagedExercises 1 and -damagedLive (with -demoHistory
    /// for good workouts beside them).
    static func broken(_ args: [String]) -> SaveFile? {
        var data: Data?
        if args.contains("-corruptFile") { data = Data("not a save file".utf8) }
        if args.contains("-newerFile") { data = Data(#"{"schemaVersion":99,"finished":"in a new form"}"#.utf8) }
        func some(_ flag: String) -> [JSONValue] {
            let n = args.firstIndex(of: flag).map { $0 + 1 < args.count ? Int(args[$0 + 1]) ?? 1 : 1 } ?? 0
            return Array(repeating: .object(["name": .int(1), "start": .string("no date")]), count: n)
        }
        let damaged = Damaged(workouts: some("-damagedWorkouts"), live: some("-damagedLive").first,
                              templates: some("-damagedTemplates"), exercises: some("-damagedExercises"))
        if damaged.count > 0 {
            var snap = Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: [])
            snap.damaged = damaged
            data = try? JSONEncoder().encode(snap)
            UserDefaults.standard.removeObject(forKey: DamagedSheet.toldKey)
        }
        guard let data else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("broken-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = SaveFile(directory: dir)
        try? data.write(to: file.url)
        return file
    }
}
#endif
