import XCTest
@testable import Again

/// The view logic of the set opened in the list: plate geometry, the scroll rule and the labels.
final class InlinePanelViewTests: XCTestCase {
    // MARK: Plates

    /// The picture at 375 wide: 375 less the panel's margins of 12 and its sides of 10.
    func testFiveFortyFivesFitAtFullWidthAt375() {
        let width: CGFloat = 375 - 2 * 12 - 2 * 10
        let geo = BarGeometry(plates: Array(repeating: 45, count: 5), unit: .lb, width: width)
        XCTAssertEqual(geo.plates.map(\.width), Array(repeating: 24, count: 5))
        XCTAssertEqual(geo.plates.map(\.height), Array(repeating: 82, count: 5))
        XCTAssertEqual(geo.grip, width * 0.18, accuracy: 0.001)
        let last = geo.plates[4]
        XCTAssertLessThanOrEqual(geo.centre(last, width: width) + last.width / 2, width)
    }

    func testPlatesNarrowOnlyWhenASideDoesNotFit() {
        let geo = BarGeometry(plates: Array(repeating: 45, count: 8), unit: .lb, width: 331)
        XCTAssertLessThan(geo.plates[0].width, 24)
        let last = geo.plates[7]
        XCTAssertEqual(last.offset + last.width, geo.room, accuracy: 0.001)
    }

    func testPlateSizesByRank() {
        let lb = BarGeometry(plates: [45, 35, 25, 10, 5, 2.5, 1.25], unit: .lb, width: 700)
        XCTAssertEqual(lb.plates.map(\.width), [24, 23, 22, 21, 18, 19, 22])
        XCTAssertEqual(lb.plates.map { ($0.height * 10).rounded() / 10 }, [82, 70.5, 59, 47.6, 39.4, 32, 27.1])
        // Kilograms by rank; the smallest stays at least 24 high.
        let kg = BarGeometry(plates: [25, 0.5], unit: .kg, width: 700)
        XCTAssertEqual(kg.plates.map(\.rank), [0, 7])
        XCTAssertEqual(kg.plates[1].height, 27.06, accuracy: 0.01)
    }

    // MARK: Scroll rule

    func testNothingMovesWhileThePanelFits() {
        XCTAssertEqual(PanelScroll.delta(valueTop: 300, bottom: 700, visible: 100...700), 0)
    }

    func testScrollsByTheOverflowOrUpToTheValueRow() {
        XCTAssertEqual(PanelScroll.delta(valueTop: 300, bottom: 750, visible: 100...700), 50)
        XCTAssertEqual(PanelScroll.delta(valueTop: 300, bottom: 1100, visible: 100...700), 200)
        XCTAssertEqual(PanelScroll.delta(valueTop: 80, bottom: 900, visible: 100...700), -20)
        XCTAssertEqual(PanelScroll.delta(valueTop: -200, bottom: 500, visible: 100...700), -300)
    }

    // MARK: Words

    private func context(_ mode: PanelContext.Mode, rpe: Double? = nil, problem: String? = nil,
                         last: SetEntry? = nil) -> PanelContext {
        PanelContext(mode: mode, number: 2, count: 3, lastTime: last, rpe: rpe, problem: problem)
    }

    func testCaption() {
        XCTAssertEqual(PanelText.caption(context(.toDo(number: 2))), "Set 2 of 3")
        XCTAssertEqual(PanelText.caption(context(.toDo(number: 2), rpe: 8)), "Set 2 of 3 · RPE 8")
        XCTAssertEqual(PanelText.caption(context(.correcting(number: 1, back: 3))), "Correcting set 1")
        let last = SetEntry(weightKg: WeightUnit.lb.toKg(150), reps: 5, done: true)
        XCTAssertEqual(PanelText.trailing(context(.toDo(number: 2), last: last), type: .weightReps, unit: .lb), "Last time 150 × 5")
        XCTAssertEqual(PanelText.trailing(context(.correcting(number: 1, back: 3)), type: .weightReps, unit: .lb), "Already logged")
    }

    func testPrimaryButton() {
        XCTAssertEqual(PanelText.primary(context(.toDo(number: 2)), value: "155 lb × 5"), "Log 155 lb × 5")
        XCTAssertEqual(PanelText.primary(context(.toDo(number: 2), problem: "Enter at least 1 rep."), value: "155 lb"), "Enter at least 1 rep.")
        XCTAssertEqual(PanelText.primary(context(.correcting(number: 1, back: 3)), value: ""), "Back to set 3")
        XCTAssertEqual(PanelText.primary(context(.correcting(number: 1, back: nil)), value: ""), "Done")
        XCTAssertEqual(PanelText.primary(context(.history), value: "155 lb × 5"), "Done")
    }

    func testTheSmallLineShowsOnlyWhileARestRuns() {
        XCTAssertNil(PanelText.whenDone(context(.toDo(number: 2)), resting: false))
        XCTAssertEqual(PanelText.whenDone(context(.toDo(number: 3)), resting: true), "set 3, when done")
        XCTAssertNil(PanelText.whenDone(context(.correcting(number: 1, back: 3)), resting: true))
        XCTAssertNil(PanelText.whenDone(context(.history), resting: true))
    }

    func testValues() {
        XCTAssertEqual(PanelText.value(.weight, text: "", kind: .weighted), "BW")
        XCTAssertEqual(PanelText.value(.weight, text: "25", kind: .weighted), "+25")
        XCTAssertEqual(PanelText.value(.weight, text: "", kind: .barbell), "–")
        XCTAssertEqual(PanelText.unit(.weight, kind: .assisted, unit: .lb), "lb assist")
        XCTAssertEqual(PanelText.unit(.weight, kind: .dumbbell, unit: .kg), "kg each")
        XCTAssertEqual(PanelText.step(.seconds, up: false, by: 15), "−15s")
        XCTAssertEqual(PanelText.step(.weight, up: true, by: 5), "+5")
    }

    func testPlateToast() {
        XCTAssertEqual(PanelText.plateToast(from: [45, 10], to: [45, 10, 10], total: "175"), "+10 each side · 175")
        XCTAssertEqual(PanelText.plateToast(from: [45, 10], to: [45], total: "135"), "−10 each side · 135")
        XCTAssertNil(PanelText.plateToast(from: [45], to: [45], total: "135"))
    }

    func testOneThingIsOpenAtATime() {
        XCTAssertEqual(PanelContent(page: .main, extra: nil), .none)
        XCTAssertEqual(PanelContent(page: .main, extra: .reps), .reps)
        XCTAssertEqual(PanelContent(page: .pick, extra: .more), .plates)
        XCTAssertEqual(PanelContent(page: .type, extra: nil), .keys)
    }

    @MainActor func testTheRepsGridStaysOutForTheSetWhoseRepsWereTapped() {
        let ui = PanelUI()
        let first = SetRef(exID: UUID(), setID: UUID())
        let second = SetRef(exID: first.exID, setID: UUID())
        ui.follow(first)
        ui.open(second, reps: true)
        ui.follow(second) // the screen notices the change afterwards
        XCTAssertEqual(ui.extra, .reps)
        ui.follow(first)
        XCTAssertNil(ui.extra)
    }

    @MainActor func testTapsAreHeldBackOnlyBrieflyAfterThePanelMoves() async throws {
        let ui = PanelUI()
        XCTAssertFalse(ui.settling)
        ui.settle(for: .milliseconds(50))
        XCTAssertTrue(ui.settling)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(ui.settling)
    }
}
