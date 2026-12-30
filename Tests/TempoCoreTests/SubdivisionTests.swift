import XCTest
import TempoCore

final class SubdivisionTests: XCTestCase {
    func testChoicesAndSpokenDescriptions() {
        let options = Subdivision.options
        XCTAssertEqual(options, [-2, -1, 1, 2, 3, 4])
        XCTAssertEqual(options.map(Subdivision.restored), options)
        XCTAssertEqual(options.map(Subdivision.label), ["1/1", "1/2", "1/4", "1/8", "1/8T", "1/16"])
        XCTAssertEqual(options.map(Subdivision.description), [
            "One click every four beats", "One click every two beats", "One click per beat",
            "2 clicks per beat", "3 clicks per beat", "4 clicks per beat"
        ])
        for value in [Int.min, -3, 0, 5, Int.max] {
            XCTAssertEqual(Subdivision.restored(value), 1)
        }
    }
}
