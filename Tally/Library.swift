import Foundation

/// Built-in exercise list, loaded from exercises.json in the app bundle
/// (261 generic exercises written for Tally, with aliases, muscles, cues and log type).
enum Library {
    private struct File: Decodable { var exercises: [ExerciseInfo] }

    static let builtIn: [ExerciseInfo] = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            assertionFailure("exercises.json missing or invalid")
            return []
        }
        return file.exercises
    }()

    /// Lower-cased name or alias -> exercise.
    static let byKey: [String: ExerciseInfo] = {
        var map: [String: ExerciseInfo] = [:]
        for e in builtIn {
            map[e.id] = e
            for a in e.aliases ?? [] where map[a.lowercased()] == nil { map[a.lowercased()] = e }
        }
        return map
    }()
}
