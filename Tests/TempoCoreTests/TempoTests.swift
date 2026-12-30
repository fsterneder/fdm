import XCTest
@testable import TempoCore
final class TempoTests: XCTestCase {
    func testBeatDragAccumulatesAndReversesAtEachLimit() {
        var drag = ValueScrubber(value: 4, bounds: 1...BeatPattern.maximumBeats, pointsPerStep: 12)
        for (points, expected) in [(11, 4), (1, 5), (120, 7), (-12, 6), (-120, 1), (12, 2)] {
            XCTAssertEqual(drag.move(upwardPoints: Double(points)), expected)
        }
    }

    func testVerticalScrubFollowsMouseDirectionAndAccumulatesSmallMoves() {
        var scrub = ValueScrubber(value: 120, bounds: 30...252, pointsPerStep: 3)
        XCTAssertEqual(scrub.move(upwardPoints: 1), 120)
        XCTAssertEqual(scrub.move(upwardPoints: 2), 121)
        XCTAssertEqual(scrub.move(upwardPoints: 9), 124)
        XCTAssertEqual(scrub.move(upwardPoints: -6), 122)
    }
    func testScrubReversesImmediatelyAfterHittingUpperBound() {
        var scrub = ValueScrubber(value: 250, bounds: 30...252, pointsPerStep: 3)
        XCTAssertEqual(scrub.move(upwardPoints: 300), 252)
        XCTAssertEqual(scrub.move(upwardPoints: -3), 251)
    }
    func testScrubReversesImmediatelyAfterHittingLowerBound() {
        var scrub = ValueScrubber(value: 31, bounds: 30...252, pointsPerStep: 3)
        XCTAssertEqual(scrub.move(upwardPoints: -300), 30)
        XCTAssertEqual(scrub.move(upwardPoints: 3), 31)
    }

    func testTempoBounds() {
        XCTAssertEqual(Tempo.clamp(0), 30)
        XCTAssertEqual(Tempo.clamp(300), 252)
    }
    func testTapAverageAndPauseReset() {
        var taps = TapTempo()
        XCTAssertNil(taps.tap(at: 0))
        XCTAssertEqual(taps.tap(at: 0.5), 120)
        XCTAssertEqual(taps.tap(at: 1), 120)
        XCTAssertNil(taps.tap(at: 4))
        XCTAssertEqual(taps.tap(at: 5), 60)
    }
    func testNonMonotonicTapResets() {
        var taps = TapTempo()
        XCTAssertNil(taps.tap(at: 1))
        XCTAssertNil(taps.tap(at: 1))
        XCTAssertNil(taps.tap(at: 0))
    }
}
