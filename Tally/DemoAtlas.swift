#if DEBUG
import Foundation

extension Store {
    /// `-atlas MODE` shows the design's own example data (Upper Body in lb), to lay a screenshot next to a
    /// board: home, ready, rest, four, all, long, first, upnext, longname, empty.
    func atlasDemo(_ mode: String) {
        let lb = WeightUnit.lb.toKg
        func sets(_ weight: Double, _ reps: [Int], done: Int = 99) -> [SetEntry] {
            reps.enumerated().map { SetEntry(weightKg: lb(weight), reps: $1, done: $0 < done) }
        }
        settings = Settings()
        settings.unit = .lb
        rest.askedPermission = true
        let long = "Incline Chest-Supported Dumbbell Row"
        customExercises = [ExerciseInfo(name: "Pause Press", logType: .weightReps), ExerciseInfo(name: long, logType: .weightReps)]
        func template(_ name: String, _ names: [String]) -> Template {
            Template(name: name, items: names.map { TemplateItem(exerciseName: $0, sets: $0 == "Barbell row" ? 2 : 3) })
        }
        templates = [template("Upper Body", ["Bench press", "Barbell row"]),
                     template("Lower Body", ["Squat", "Romanian deadlift", "Leg press", "Calf raise", "Leg curl"]),
                     template("Full Body", ["Squat", "Bench press", "Barbell row", "Overhead press", "Lat pulldown", "Leg curl", "Calf raise", "Bicep curl"])]
        if mode == "empty" { templates = [Template(name: "Upper Body")] }
        if mode == "longname" { templates = [template("Upper Body · Chest, Shoulders and Triceps", [long, "Barbell row"])] }

        var last = Workout(name: "Upper Body", start: .now.addingTimeInterval(-3 * 86_400))
        last.end = last.start.addingTimeInterval(28 * 60)
        last.exercises = [ExerciseEntry(name: "Bench press", sets: sets(135, [5, 5, 5])),
                          ExerciseEntry(name: "Barbell row", sets: sets(95, [8, 8])),
                          ExerciseEntry(name: long, sets: sets(35, Array(repeating: 8, count: 20)))]
        if mode == "upnext" { last.exercises.removeLast() }
        finished = mode == "home" ? [] : [last]

        var w = Workout(name: "Upper Body", start: .now.addingTimeInterval(-24 * 60 - 10))
        let logged = ["rest": 3, "four": 4, "all": 5][mode] ?? 0
        switch mode {
        case "ready", "rest", "four", "all":
            w.exercises = [ExerciseEntry(name: "Bench press", sets: sets(135, logged == 0 ? [5, 5, 5] : [5, 5, 6], done: logged)),
                           ExerciseEntry(name: "Barbell row", sets: sets(95, [8, 8], done: logged - 3))]
        case "long": w.exercises = [ExerciseEntry(name: long, sets: sets(35, Array(repeating: 8, count: 20), done: 17))]
        case "first": w.exercises = [ExerciseEntry(name: "Pause Press", sets: [SetEntry(), SetEntry()])]
        default: return
        }
        active = w
        if mode == "rest" || mode == "long", let done = w.exercises[0].sets.last(where: \.done) {
            rest.start(seconds: 90, anchor: done.id)
            rest.adjust(by: -12)
        }
    }
}
#endif
