import XCTest
@testable import Tally

/// What Progress draws and says (design P01-P12, G01-G12): values per log type, gaps, same-day
/// sessions, which way is better, and what is comparable.
final class ProgressTests: XCTestCase {
    private var cal: Calendar { .current }
    private var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 20))! }

    private func lb(_ v: Double) -> Double { WeightUnit.lb.toKg(v) }
    private func set(_ weight: Double?, _ reps: Int) -> SetEntry { SetEntry(weightKg: weight.map(lb), reps: reps, done: true) }

    private func session(_ month: Int, _ day: Int, hour: Int = 12, _ sets: [SetEntry], workout: String = "Upper Body") -> ExerciseSession {
        let d = cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
        return ExerciseSession(workoutID: UUID(), date: d, sets: sets, workoutName: workout)
    }

    private func trend(_ all: [ExerciseSession], _ metric: ProgressMetric, _ range: ProgressRange = .all,
                       picked: UUID? = nil, lastTime: LastTimeMode = .any) -> ProgressTrend {
        ProgressTrend(all, metric: metric, range: range, unit: .lb, picked: picked, lastTime: lastTime, now: now)
    }

    private var bench: [ExerciseSession] {
        zip([(11, 21), (11, 28), (12, 5), (12, 12)], [120.0, 125, 130, 135]).map { d, w in
            session(d.0, d.1, [set(w, 5), set(w, 5), set(w, 5)])
        }
    }

    // MARK: Values

    /// `ProgressMetric.volume` adds up every weight, so it may only be offered where that is the volume
    /// that counts (`Lift.volume(_:_:)`): never for assistance, reps, time or distance.
    func testVolumeIsOfferedOnlyForLoadedLifts() throws {
        let s = session(12, 12, [set(100, 5), set(100, 5)])
        for type in LogType.allCases {
            let options = ProgressMetric.options(type, [s])
            XCTAssertEqual(options.contains(.volume), type == .weightReps, "\(type)")
            if options.contains(.volume) {
                XCTAssertEqual(try XCTUnwrap(ProgressMetric.volume.best(in: s)).value, Lift.volume(s.sets, type))
            }
        }
    }

    func testOneTrainingByFourMetrics() throws {
        XCTAssertEqual(trend(bench, .e1RM).points.map(\.value), [140, 146, 152, 158])
        XCTAssertEqual(trend(bench, .heaviest).points.map(\.value), [120, 125, 130, 135])
        XCTAssertEqual(trend(bench, .volume).points.map(\.value), [1800, 1875, 1950, 2025])
        XCTAssertEqual(trend(bench, .totalReps).points.map(\.value), [15, 15, 15, 15])
        let t = trend(bench, .volume), last = try XCTUnwrap(t.selected)
        XCTAssertEqual(t.valueText(last), "2025 lb")
        XCTAssertEqual(t.detail(last), "135 lb × 5 · 3 sets")
    }

    func testEachLogTypeHasItsOwnMetric() {
        XCTAssertEqual(ProgressMetric.options(.weightReps, bench), [.totalReps, .e1RM, .heaviest, .volume])
        XCTAssertEqual(ProgressMetric.options(.weightReps, [session(12, 1, [set(nil, 8)])]), [.totalReps], "never weighted")
        for (type, metric) in [(LogType.reps, ProgressMetric.bestSet), (.duration, .longest), (.distanceDuration, .furthest),
                               (.weightedBodyweight, .added), (.assistedBodyweight, .assistance)] {
            XCTAssertEqual(ProgressMetric.options(type, bench), [metric])
        }
    }

    func testBodyweightWithoutAddedWeightShowsReps() {
        let none = [session(12, 5, [set(nil, 8), set(nil, 7)]), session(12, 12, [set(0, 9), set(nil, 8)])]
        XCTAssertEqual(ProgressMetric.options(.weightedBodyweight, none), [.totalReps])
        XCTAssertEqual(trend(none, .totalReps).points.map(\.value), [15, 17])
        // One session with a weight is enough; the one without stays a gap, not a 0.
        let some = [none[0], session(12, 12, [set(15, 8)])]
        XCTAssertEqual(ProgressMetric.options(.weightedBodyweight, some), [.added])
        XCTAssertEqual(trend(some, .added).rows.map(\.value), [nil, 15])
    }

    func testWeeksFollowTheTimeZone() throws {
        let was = NSTimeZone.default
        defer { NSTimeZone.default = was }
        // Monday 03:00 in Tokyo is still Sunday in Los Angeles.
        let d = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-13T18:00:00Z"))
        var starts: [Date] = []
        for id in ["Asia/Tokyo", "America/Los_Angeles"] {
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: id))
            XCTAssertEqual(Calendar.mondayFirst.timeZone.identifier, id)
            starts.append(Calendar.mondayFirst.startOfWeek(d))
        }
        let iso = ISO8601DateFormatter()
        XCTAssertEqual(starts.map(iso.string), ["2026-12-13T15:00:00Z", "2026-12-07T08:00:00Z"])
    }

    func testBestSetTimeAndDistance() throws {
        let reps = trend([session(12, 12, [SetEntry(reps: 14, done: true), SetEntry(reps: 12, done: true), SetEntry(reps: 10, done: true)])], .bestSet)
        XCTAssertEqual(reps.valueText(reps.rows[0]), "14 reps")
        XCTAssertEqual(reps.detail(reps.rows[0]), "36 total")
        let plank = trend([session(12, 12, [SetEntry(seconds: 75, done: true), SetEntry(seconds: 90, done: true)])], .longest)
        XCTAssertEqual(plank.valueText(plank.rows[0]), "1:30")
        // The time shown is that of the furthest set, not the longest one.
        let run = trend([session(12, 12, [SetEntry(seconds: 1700, distanceM: WeightUnit.lb.toMetres(3.1), done: true),
                                          SetEntry(seconds: 2400, distanceM: WeightUnit.lb.toMetres(2), done: true)])], .furthest)
        XCTAssertEqual(run.valueText(run.rows[0]), "3.1 mi")
        XCTAssertEqual(run.detail(run.rows[0]), "28:20")
    }

    // MARK: Missing values

    func testMissingIsNeverZero() {
        let none = [SetEntry(done: true)]
        for m in [ProgressMetric.totalReps, .e1RM, .heaviest, .volume, .bestSet, .longest, .furthest, .added, .assistance] {
            let t = trend([session(12, 5, none)], m)
            XCTAssertNil(m.best(in: session(12, 5, none)), "\(m)")
            XCTAssertTrue(t.points.isEmpty, "\(m)")
            XCTAssertNil(t.selected)
            XCTAssertEqual(t.rows.count, 1, "the session stays in the list")
        }
        // Reps without a weight: unknown assistance, not none.
        let a = trend([session(12, 5, [set(35, 6)]), session(12, 12, [set(nil, 8)])], .assistance)
        XCTAssertEqual(a.points.map(\.value), [35])
        XCTAssertNil(Lift.score(set(nil, 8), .assistedBodyweight))
        // But written down as 0 it is a real value, and the best there is.
        XCTAssertEqual(trend([session(12, 5, [set(0, 6)])], .assistance).points.map(\.value), [0])
    }

    func testEstimateNeedsOneToTenReps() throws {
        let t = trend([session(12, 5, [set(125, 14)]), session(12, 12, [set(135, 12)])], .e1RM)
        XCTAssertTrue(t.points.isEmpty)
        XCTAssertEqual(t.rows.map { t.detail($0) }, ["125 lb × 14", "135 lb × 12"])
        XCTAssertEqual(trend([session(12, 5, [set(100, 1), set(100, 10), set(100, 11)])], .e1RM).points.map(\.value), [133])
        XCTAssertEqual(trend([session(12, 5, [set(100, 1)])], .e1RM).points.map(\.value), [100], "a single is itself")
    }

    func testMetricWithoutValueForThePickFallsBackAndSaysSo() throws {
        let all = [session(12, 5, [set(130, 5)]), session(12, 12, [set(135, 12)])]
        let t = trend(all, .e1RM, picked: all[1].workoutID)
        XCTAssertEqual(t.selected?.id, all[0].workoutID)
        let note = try XCTUnwrap(t.note)
        XCTAssertTrue(note.contains("has no estimate"), note)
        // The pick is only out of sight: another metric shows it again.
        let back = trend(all, .heaviest, picked: all[1].workoutID)
        XCTAssertEqual(back.selected?.id, all[1].workoutID)
        XCTAssertNil(back.note)
    }

    // MARK: Selection and period

    func testPickHoldsAcrossMetricsAndPeriods() {
        let id = bench[2].workoutID
        var all = bench
        all[2].workoutID = id
        for m in [ProgressMetric.totalReps, .e1RM, .heaviest, .volume] {
            for r in ProgressRange.allCases { XCTAssertEqual(trend(all, m, r, picked: id).selected?.id, id) }
        }
        XCTAssertEqual(trend(all, .heaviest).selected?.id, all[3].workoutID, "the newest until one is picked")
    }

    func testRangeCountsBackFromTodayInclusive() {
        let sets = [set(100, 5)]
        let all = [session(9, 11, sets), session(9, 12, sets), session(11, 11, hour: 23, sets), session(11, 12, hour: 0, sets),
                   session(12, 12, hour: 23, sets), session(12, 13, sets)]
        XCTAssertEqual(trend(all, .heaviest, .month).rows.count, 2, "Nov 12 at midnight to the end of Dec 12")
        XCTAssertEqual(trend(all, .heaviest, .quarter).rows.count, 4)
        XCTAssertEqual(trend(all, .heaviest, .all).rows.count, 6)
        XCTAssertTrue(trend([all[0]], .heaviest, .month).rows.isEmpty)
    }

    func testTwoSessionsOnOneDayAreTwoPoints() {
        let all = [session(12, 5, [set(125, 5)]), session(12, 12, hour: 7, [set(130, 5)]), session(12, 12, hour: 18, [set(135, 5)])]
        let t = trend(all, .heaviest, picked: all[1].workoutID)
        XCTAssertEqual(t.points.map(\.value), [125, 130, 135])
        XCTAssertEqual(t.points.map(\.sharesDay), [false, true, true])
        XCTAssertEqual(Set(t.points.map(\.label)).count, 3, "told apart by their time")
        XCTAssertEqual(t.selected?.id, all[1].workoutID)
        XCTAssertNotEqual(t.selected?.fullLabel, t.selected?.label, "with the date in the caption")
    }

    // MARK: Comparing

    func testMoreRepsOnlyWithTheSameWeightAndSets() {
        let before = session(12, 5, [set(135, 5), set(135, 5), set(135, 5), set(135, 5)])
        func gain(_ sets: [SetEntry]) -> String? { trend([before, session(12, 12, sets)], .totalReps).gain }
        XCTAssertEqual(gain([set(135, 6), set(135, 5), set(135, 5), set(135, 5)]), "+1")
        XCTAssertNil(gain([set(140, 6), set(140, 5), set(140, 5), set(140, 5)]), "another weight")
        XCTAssertNil(gain([set(135, 12), set(135, 12)]), "another number of sets")
        XCTAssertNil(gain([set(nil, 6), set(135, 5), set(135, 5), set(135, 5)]), "a weight is missing")
        XCTAssertNil(gain(before.sets), "unchanged")
        XCTAssertNil(trend([before], .totalReps).gain, "nothing before it")
        // An older point is shown as it was.
        let all = [session(11, 28, before.sets), session(12, 5, [set(135, 6), set(135, 5), set(135, 5), set(135, 5)]), session(12, 12, before.sets)]
        XCTAssertNil(trend(all, .totalReps, picked: all[1].workoutID).gain)
    }

    func testLastTimeSettingPicksWhatToCompareWith() {
        let all = [session(12, 1, [set(135, 5)], workout: "Upper A"), session(12, 5, [set(135, 7)], workout: "Upper B"),
                   session(12, 12, [set(135, 6)], workout: "upper a")]
        XCTAssertNil(trend(all, .totalReps).gain)
        XCTAssertEqual(trend(all, .totalReps, lastTime: .sameName).gain, "+1")
    }

    func testLessAssistanceIsBetter() {
        let all = [session(12, 6, [set(35, 6), set(40, 8)]), session(12, 12, [set(30, 6), set(45, 6)])]
        let t = trend(all, .assistance)
        XCTAssertEqual(t.points.map(\.value), [35, 30], "the least of each session")
        XCTAssertEqual(t.valueText(t.points[1]), "30 lb assist")
        XCTAssertEqual(t.lessAssistance, "5 lb less assistance · 6 reps each time")
        XCTAssertNil(trend([all[0], session(12, 12, [set(30, 4)])], .assistance).lessAssistance, "fewer reps")
        XCTAssertNil(trend([all[1], session(12, 12, hour: 21, [set(35, 6)])], .assistance).lessAssistance, "more help")
    }

    // MARK: Axis

    func testAxis() {
        XCTAssertEqual(ProgressTrend.axis([17, 19, 20, 21]), [16, 19, 22])
        XCTAssertEqual(ProgressTrend.axis([10, 12, 11, 14]), [9, 12, 15])
        XCTAssertEqual(ProgressTrend.axis([2.1, 2.7, 2.5, 3.1]), [2, 2.6, 3.2])
        XCTAssertEqual(ProgressTrend.axis([10, 10]), [9, 10, 11], "a flat line has a step either side")
        XCTAssertEqual(ProgressTrend.axis([0, 1]), [0, 2, 4], "never below 0")
        XCTAssertEqual(ProgressTrend.axis([]), [])
        for values in [[0.0], [2.5, 60], [1, 1000], [61.23, 65.77]] {
            let t = ProgressTrend.axis(values)
            XCTAssertLessThanOrEqual(t[0], values.min()!)
            XCTAssertGreaterThanOrEqual(t[2], values.max()!)
        }
    }

    func testNearestPointAndLabelsThatFit() {
        XCTAssertEqual(ProgressTrend.nearest(100, in: [54, 140, 226]), 1)
        XCTAssertEqual(ProgressTrend.nearest(97, in: [54, 140, 226]), 1, "halfway: the newer")
        XCTAssertNil(ProgressTrend.nearest(1, in: []))
        let centers = (0..<30).map { 54 + Double($0) * 258 / 29 }
        let shown = ProgressTrend.visibleLabels(centers: centers, widths: Array(repeating: 40, count: 30), selected: 14)
        XCTAssertTrue(shown.isSuperset(of: [0, 14, 29]))
        let sorted = shown.sorted().map { centers[$0] }
        XCTAssertTrue(zip(sorted, sorted.dropFirst()).allSatisfy { $1 - $0 >= 46 })
    }
}
