import SwiftUI
import UIKit

// Small pieces of the live workout screen (WorkoutView): caps labels, the small load drawing in the
// set editor, and the reorder sheet.

extension Workout {
    /// Sets planned in the workout, logged or not.
    var plannedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    /// What Finish saves: logged sets only, no empty exercises, ended now.
    func finishedCopy(at end: Date) -> Workout {
        var w = self
        for i in w.exercises.indices { w.exercises[i].sets.removeAll { !$0.done } }
        w.exercises.removeAll { $0.sets.isEmpty }
        w.end = end
        return w
    }

    /// Sets logged so far.
    var loggedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }

    /// True once every planned set is logged (and there is at least one).
    var allSetsLogged: Bool { plannedSetCount > 0 && loggedSetCount == plannedSetCount }

    /// Something is logged and nothing is left to do; the rest, if any, was skipped.
    var nothingLeft: Bool { loggedSetCount > 0 && !exercises.contains { $0.sets.contains(where: \.isToDo) } }
}

