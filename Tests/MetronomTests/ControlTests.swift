import XCTest
import AppKit
import Carbon.HIToolbox
@testable import Metronom

final class ControlTests: XCTestCase {
    func testKeyRepeatAndModifiers() {
        let tap = InstrumentShortcut(code: kVK_ANSI_T, characters: "t", flags: [])
        let tab = InstrumentShortcut(code: kVK_Tab, characters: "\t", flags: [])
        let slash = InstrumentShortcut(code: kVK_ANSI_Backslash, characters: "\\", flags: .option)
        XCTAssertEqual(tap, .tap)
        XCTAssertEqual(tab, .widget)
        XCTAssertEqual(slash, .widget)
        XCTAssertFalse(InstrumentShortcut.tap.repeats)
        XCTAssertFalse(InstrumentShortcut.widget.repeats)
        XCTAssertTrue(InstrumentShortcut.tempo(1).repeats)
        XCTAssertNil(InstrumentShortcut(code: kVK_ANSI_M, characters: "m", flags: .command))
        XCTAssertEqual(InstrumentShortcut(code: kVK_UpArrow, characters: "", flags: .shift), .gap(1))
        XCTAssertEqual(InstrumentShortcut(code: kVK_LeftArrow, characters: "", flags: .shift), .sound(-1))
    }

    @MainActor func testPopoverAndDragShortcutAvailability() async {
        let suite = "fdm.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = Metronome(defaults: defaults, audio: TestEngine())
        let windows = WindowModes()
        windows.showingSettings = true
        XCTAssertTrue(InstrumentShortcut.tap.enabled(model: model, windows: windows))
        for action in [InstrumentShortcut.widget, .tempo(1), .transport, .sound(1), .gap(1)] {
            XCTAssertFalse(action.enabled(model: model, windows: windows))
        }
        windows.showingSettings = false
        model.isDraggingValue = true
        XCTAssertFalse(InstrumentShortcut.tap.enabled(model: model, windows: windows))
        XCTAssertFalse(InstrumentShortcut.widget.enabled(model: model, windows: windows))
    }

    @MainActor func testWidgetMovesOnlyWhenItsScreenDisappears() async {
        let primary = CGRect(x: 0, y: 30, width: 1200, height: 850)
        let secondary = CGRect(x: -1200, y: 0, width: 1200, height: 900)
        let main = CGRect(x: 200, y: 300, width: 512, height: 300)
        let panel = CGRect(x: -600, y: 20, width: 300, height: 46)
        XCTAssertNil(WindowModes.replacementOrigin(for: panel, main: main, screens: [primary, secondary]))
        XCTAssertEqual(WindowModes.replacementOrigin(for: panel, main: main, screens: [primary]),
                       CGPoint(x: 200, y: 554))
        XCTAssertEqual(WindowModes.replacementOrigin(for: panel, main: panel, screens: [primary]),
                       CGPoint(x: 0, y: 30))
    }

    func testFourThroughSevenBeatsFillTheSameSpan() {
        for count in 4...7 {
            let gap = DisplayGeometry.beatSpacing(for: count)
            let diameter = min(DisplayGeometry.mainBeatDiameter,
                               (DisplayGeometry.width - CGFloat(count - 1) * gap) / CGFloat(count))
            let total = CGFloat(count) * diameter + CGFloat(count - 1) * gap
            XCTAssertEqual(total, DisplayGeometry.width, accuracy: 0.001)
        }
    }

    @MainActor func testWidgetPositionPersistenceAndValidation() async {
        let suite = "fdm.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = WindowModes(defaults: defaults)
        XCTAssertNil(first.savedWidgetOrigin)

        first.saveWidgetOrigin(CGPoint(x: 420, y: 680))
        first.saveWidgetOrigin(CGPoint(x: CGFloat.nan, y: 100))
        first.saveWidgetOrigin(CGPoint(x: 100, y: CGFloat.infinity))

        let restored = WindowModes(defaults: defaults)
        XCTAssertEqual(restored.savedWidgetOrigin, CGPoint(x: 420, y: 680))

        // Off-screen saved origin relocates onto the visible display.
        restored.saveWidgetOrigin(CGPoint(x: -900, y: 40))
        let panel = CGRect(origin: restored.savedWidgetOrigin!,
                           size: CGSize(width: DisplayGeometry.widgetWidth, height: DisplayGeometry.widgetHeight))
        let primary = CGRect(x: 0, y: 30, width: 1200, height: 850)
        let main = CGRect(x: 200, y: 300, width: 468, height: 276)
        XCTAssertEqual(WindowModes.replacementOrigin(for: panel, main: main, screens: [primary]),
                       CGPoint(x: 200, y: 530))
    }
}
