import XCTest
@testable import Metronom

final class RecoveryTests: XCTestCase {
    @MainActor private func withEngine(_ check: (Metronome, TestEngine) async -> Void) async {
        let suite = "fdm.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let engine = TestEngine()
        let model = Metronome(defaults: defaults, audio: engine)
        defer {
            model.stop()
            defaults.removePersistentDomain(forName: suite)
        }
        await check(model, engine)
    }

    @MainActor func testFailedStartCanRetry() async {
        await withEngine { model, engine in
            engine.failNextStart = true
            model.start()
            XCTAssertFalse(model.playing)
            XCTAssertNotNil(model.error)
            model.start()
            XCTAssertNil(model.error)
            XCTAssertTrue(engine.running)
            XCTAssertTrue(model.playing)
        }
    }

    @MainActor func testRepeatedChangesAndStopDuringRecovery() async {
        await withEngine { model, engine in
            engine.onInterruption?(.configurationChanged)
            XCTAssertNil(model.recovery)
            model.start()
            engine.onInterruption?(.configurationChanged)
            let first = model.recovery
            engine.onInterruption?(.configurationChanged)
            XCTAssertTrue(first?.isCancelled == true)
            model.setBeats(7)
            model.bpm = 145
            await model.recovery?.value
            XCTAssertEqual(engine.starts, 2)
            XCTAssertTrue(engine.running)
            XCTAssertEqual(engine.configuration?.beats, 7)
            XCTAssertEqual(engine.configuration?.bpm, 145)
            engine.onInterruption?(.configurationChanged)
            let pending = model.recovery
            model.stop()
            await pending?.value
            XCTAssertFalse(model.playing)
            XCTAssertFalse(engine.running)
            XCTAssertEqual(engine.starts, 2)
        }
    }

    @MainActor func testSleepWakeAndFailedRecovery() async {
        await withEngine { model, engine in
            model.start()
            engine.onInterruption?(.willSleep)
            engine.onInterruption?(.configurationChanged)
            XCTAssertFalse(engine.running)
            XCTAssertNil(model.recovery)
            engine.onInterruption?(.didWake)
            await model.recovery?.value
            XCTAssertTrue(engine.running)
            XCTAssertEqual(engine.starts, 2)
            engine.failNextStart = true
            engine.onInterruption?(.configurationChanged)
            await model.recovery?.value
            XCTAssertFalse(model.playing)
            XCTAssertFalse(engine.running)
            XCTAssertTrue(model.error?.contains("resume") == true)
            engine.onInterruption?(.willSleep)
            engine.onInterruption?(.didWake)
            XCTAssertNil(model.recovery)
            XCTAssertEqual(engine.starts, 3)
        }
    }

    @MainActor func testQuitCancelsPendingRestart() async {
        await withEngine { model, engine in
            let lifecycle = AppLifecycle()
            lifecycle.model = model
            model.start()
            engine.onInterruption?(.configurationChanged)
            let pending = model.recovery
            lifecycle.applicationWillTerminate(Notification(name: Notification.Name("test")))
            await pending?.value
            XCTAssertFalse(engine.running)
            XCTAssertFalse(model.playing)
            XCTAssertEqual(engine.starts, 1)
        }
    }
}
