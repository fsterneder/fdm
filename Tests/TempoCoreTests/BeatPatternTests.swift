import XCTest
@testable import TempoCore

final class BeatPatternTests: XCTestCase {
    func testSavedLargerMetersClampWithoutChangingAccent() {
        for saved in [8, 9, Int.max] {
            for accent in [false, true] {
                let pattern = BeatPattern(savedBeats: saved, savedAccent: accent)
                XCTAssertEqual(pattern.beats, 7)
                XCTAssertEqual(pattern.accent, accent)
            }
        }
    }

    func testLegacyNoAccentMigratesToFourBeatsWithAccentOff() {
        for saved in [0, 1] {
            let pattern = BeatPattern(savedBeats: saved, savedAccent: nil)
            XCTAssertEqual(pattern.beats, 4)
            XCTAssertFalse(pattern.accent)
        }
    }
    func testExplicitOneBeatAndAccentAreIndependent() {
        for accent in [false, true] {
            let pattern = BeatPattern(savedBeats: 1, savedAccent: accent)
            XCTAssertEqual(pattern.beats, 1)
            XCTAssertEqual(pattern.accent, accent)
        }
        let normal = BeatPattern(savedBeats: 3, savedAccent: nil)
        XCTAssertEqual(normal.beats, 3)
        XCTAssertTrue(normal.accent)
    }
}
