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

/// `-demoEditSet -demoPanel NAME` shows one state of "Edit set" on made-up values instead of the stored set,
/// to lay it next to the design. NAME is a case below.
struct PanelDemo {
    enum State: String, CaseIterable {
        case main, changed, plates0, plates, plates335, typeTotal, typeSide, typeSideFresh, typeReps
        case empty, unloadable, unloadablePlates, tooLight, tooLightPlates, dumbbell, dumbbellPick, dumbbellType
        case kettlebell, machine, assisted, belt, beltPlates, reps, repsPick, repsType, plank, plankPick, plankType
        case distance, distancePick, rest, finished, longName, kgPlates, bar35
    }
    let state: State

    static var launched: PanelDemo? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-demoPanel"), i + 1 < args.count else { return nil }
        return State(rawValue: args[i + 1]).map(PanelDemo.init)
    }

    var sheet: EditSetSheet {
        let unit: WeightUnit = state == .kgPlates ? .kg : .lb
        func kg(_ v: Double) -> Double { unit.toKg(v) }
        var name = "Bench press", kind = PanelKind.barbell, type = LogType.weightReps, equipment: Equipment? = .barbell
        var set = SetEntry(weightKg: kg(135), reps: 8), last: SetEntry? = SetEntry(weightKg: kg(135), reps: 8, done: true)
        var time: SetEntry? = SetEntry(weightKg: kg(130), reps: 8, done: true)
        func other(_ n: String, _ k: PanelKind, _ t: LogType, _ e: Equipment?, _ s: SetEntry) {
            (name, kind, type, equipment, set) = (n, k, t, e, s)
            (last, time) = (SetEntry(weightKg: s.weightKg, reps: s.reps, seconds: s.seconds, distanceM: s.distanceM, done: true), nil)
        }
        switch state {
        case .changed: set.weightKg = kg(145)
        case .plates0: set.weightKg = kg(45)
        case .plates335: set.weightKg = kg(335)
        case .empty: set.weightKg = nil
        case .unloadable, .unloadablePlates: set.weightKg = kg(146)
        case .tooLight, .tooLightPlates: set = SetEntry(weightKg: kg(30), reps: 8, done: true)
        case .kgPlates: set = SetEntry(weightKg: 102.5, reps: 5); (last, time) = (nil, set)
        case .dumbbell, .dumbbellPick, .dumbbellType:
            other("Dumbbell press", .dumbbell, .weightReps, .dumbbell, SetEntry(weightKg: kg(35), reps: 10))
        case .kettlebell: other("Kettlebell swing", .kettlebell, .weightReps, .kettlebell, SetEntry(weightKg: kg(35), reps: 15))
        case .machine: other("Leg press", .machine, .weightReps, .machine, SetEntry(weightKg: kg(180), reps: 10))
        case .assisted: other("Assisted pull-up", .assisted, .assistedBodyweight, .machine, SetEntry(weightKg: kg(40), reps: 8))
        case .belt: other("Pull-up", .weighted, .weightedBodyweight, .bodyweight, SetEntry(weightKg: kg(25), reps: 8))
        case .beltPlates: other("Pull-up", .weighted, .weightedBodyweight, .bodyweight, SetEntry(weightKg: kg(26), reps: 8))
        case .reps, .repsPick, .repsType: other("Push-up", .reps, .reps, .bodyweight, SetEntry(reps: 15))
        case .plank, .plankPick, .plankType: other("Plank", .duration, .duration, .bodyweight, SetEntry(seconds: 60))
        case .distance, .distancePick:
            other("Running", .distance, .distanceDuration, nil, SetEntry(seconds: 1700, distanceM: unit.toMetres(3.1)))
        case .longName: name = "Incline Chest-Supported Dumbbell Row"; kind = .number; equipment = .smithMachine
        default: break
        }
        let state = state
        BarChoice.store(state == .bar35 ? 35 : BarbellLoad.barWeight(unit), "demo-panel", unit)
        var sheet = EditSetSheet(
            name: name, position: "Set 2 of 3", draft: SetDraft(set, type: type, unit: unit), kind: kind, equipment: equipment,
            exerciseKey: "demo-panel", lastSet: last, lastTime: time, finished: state == .finished,
            onRemove: state == .finished ? {} : nil,
            prepare: { p in
                func keys(_ text: String) {
                    for c in text { p.press(c == "." ? .point : .digit(c.wholeNumberValue ?? 0)) }
                }
                switch state {
                case .plates0, .plates, .plates335, .unloadablePlates, .tooLightPlates, .dumbbellPick, .beltPlates,
                     .repsPick, .plankPick, .distancePick, .kgPlates: p.openPick()
                case .typeTotal: p.openTyping(.weight); keys("147.5")
                case .typeSide: p.openTyping(.weight); p.setEachSide(true); keys("145")
                case .typeSideFresh: p.openTyping(.weight); p.setEachSide(true)
                case .dumbbellType: p.openTyping(.weight)
                case .typeReps, .repsType: p.openTyping(.reps)
                case .plankType: p.openTyping(.seconds)
                default: break
                }
            }) { _ in }
        if state == .rest { sheet.demoRest = "1:12" }
        return sheet
    }
}
#endif
