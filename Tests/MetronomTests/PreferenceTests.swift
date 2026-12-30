import XCTest
@testable import Metronom

final class PreferenceTests: XCTestCase {
    func testLegacyThemeNames() {
        let migrations: [String: InstrumentTheme] = [
            "default": .charcoal, "solarizedDark": .solarizedLight, "midnight": .nord,
            "forest": .gruvbox, "burgundy": .dracula, "white": .paperColorLight,
            "githubLight": .paperColorLight, "monokai": .dracula, "unknown": .charcoal
        ]
        for (name, theme) in migrations { XCTAssertEqual(InstrumentTheme.restored(name), theme) }
        for theme in InstrumentTheme.allCases { XCTAssertEqual(InstrumentTheme.restored(theme.rawValue), theme) }
    }

    @MainActor func testMigrationAndRelaunch() async {
        let suite = "fdm.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(1, forKey: "beats")
        defaults.set(7, forKey: "gapLength")
        defaults.set("forest", forKey: "theme")
        let first = Metronome(defaults: defaults, audio: TestEngine())
        XCTAssertEqual(first.beats, 4)
        XCTAssertFalse(first.accent)
        XCTAssertEqual(first.gapBars, 2)
        XCTAssertEqual(first.theme, .gruvbox)
        first.setBeats(1)
        first.volume = 0.37
        first.toggleMute()
        first.bpm = 999
        XCTAssertEqual(defaults.integer(forKey: "bpm"), 252)
        first.bpm = 145
        first.subdivisions = -2
        first.gap = -1
        first.sound = 4
        let second = Metronome(defaults: defaults, audio: TestEngine())
        XCTAssertEqual(second.beats, 1)
        XCTAssertFalse(second.accent)
        XCTAssertEqual(second.gapBars, 2)
        XCTAssertEqual(second.bpm, 145)
        XCTAssertEqual(second.subdivisions, -2)
        XCTAssertEqual(second.gap, -1)
        XCTAssertEqual(second.sound, 4)
        XCTAssertEqual(second.volume, 0)
        second.toggleMute()
        XCTAssertEqual(second.volume, 0.37)
    }

    @MainActor func testInvalidPreferences() async {
        let suite = "fdm.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for key in ["bpm", "beats", "gap", "gapBars", "subdivisions", "volume", "sound"] {
            defaults.set(999, forKey: key)
        }
        let model = Metronome(defaults: defaults, audio: TestEngine())
        XCTAssertEqual(model.bpm, 252)
        XCTAssertEqual(model.beats, 7)
        XCTAssertEqual(model.gap, 0)
        XCTAssertEqual(model.gapBars, 8)
        XCTAssertEqual(model.subdivisions, 1)
        XCTAssertEqual(model.volume, 1)
        XCTAssertEqual(model.sound, 4)
    }
}
