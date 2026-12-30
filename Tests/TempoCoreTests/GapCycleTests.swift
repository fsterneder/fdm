import XCTest
@testable import TempoCore

final class GapCycleTests: XCTestCase {
    func testOldBeatLengthsMigrateToWholeBarsOnce() {
        XCTAssertEqual(GapCycle.restoredLength(savedBars: nil, legacyBeats: 4, beatsPerBar: 4), 1)
        XCTAssertEqual(GapCycle.restoredLength(savedBars: nil, legacyBeats: 8, beatsPerBar: 4), 2)
        XCTAssertEqual(GapCycle.restoredLength(savedBars: nil, legacyBeats: 5, beatsPerBar: 3), 2)
        XCTAssertEqual(GapCycle.restoredLength(savedBars: nil, legacyBeats: nil, beatsPerBar: 4), 1)
        XCTAssertEqual(GapCycle.restoredLength(savedBars: 3, legacyBeats: 8, beatsPerBar: 4), 3)
        XCTAssertEqual(GapCycle.restoredLength(savedBars: 20, legacyBeats: nil, beatsPerBar: 4), 8)
    }
}
