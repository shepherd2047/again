#if DEBUG
import Foundation

extension Store {
    /// `-demoOwn`: own exercises that are in workouts, unused and removed. `-demoBackups`: daily backups,
    /// one of them broken and one from a newer version, and a safety copy, in the demo folder.
    func demoYourData(_ args: [String]) {
        if args.contains("-demoOwn"), ownExercise("Pause Press") == nil {
            var removed = ExerciseInfo(name: "Old Machine Row", bodyPart: .back, equipment: .machine)
            removed.setHidden(true)
            customExercises += [ExerciseInfo(name: "Pause Press", bodyPart: .chest, equipment: .barbell),
                                ExerciseInfo(name: "Wall Sit Hold", bodyPart: .legs, logType: .duration),
                                removed]
            for i in finished.indices where i % 3 == 0 {
                finished[i].exercises.append(ExerciseEntry(name: "Pause Press", sets: [SetEntry(weightKg: 60, reps: 5, done: true)]))
            }
            for i in finished.indices.prefix(2) {
                finished[i].exercises.append(ExerciseEntry(name: "Old Machine Row", sets: [SetEntry(weightKg: 40, reps: 10, done: true)]))
            }
        }
        guard args.contains("-demoBackups") || args.contains("-noBackups") else { return }
        let fm = FileManager.default
        try? fm.removeItem(at: file.backupsDirectory)
        guard args.contains("-demoBackups") else { return }
        try? fm.createDirectory(at: file.backupsDirectory, withIntermediateDirectories: true)
        func url(_ days: Int) -> URL {
            let day = Date.now.addingTimeInterval(Double(-days) * 86_400).formatted(.iso8601.year().month().day())
            return file.backupsDirectory.appendingPathComponent("\(SaveFile.backupPrefix)\(day).json")
        }
        var older = snapshot
        older.active = nil
        for (days, drop) in [(1, 1), (2, 3)] {
            older.finished = Array(snapshot.finished.dropLast(drop))
            try? JSONEncoder().encode(older).write(to: url(days))
        }
        try? Data("not a backup".utf8).write(to: url(3))
        try? Data(#"{"schemaVersion":99,"finished":[]}"#.utf8).write(to: url(4))
        _ = try? file.writeSafetyCopy(older, now: .now.addingTimeInterval(-3600))
    }
}
#endif
