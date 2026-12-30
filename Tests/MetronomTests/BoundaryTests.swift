import XCTest
import RealtimeAudio
import TempoCore
@testable import Metronom

final class BoundaryTests: XCTestCase {
    func testSwiftAndCUseTheSameLimits() {
        for extreme in [Int.min, Int.max] {
            guard let engine = FDMEngineCreate(48000, 1) else { return XCTFail("No engine") }
            defer { FDMEngineDestroy(engine) }
            let request = PlaybackConfiguration(bpm: extreme, beats: extreme, subdivisions: extreme,
                                                voice: extreme, accent: true, gap: extreme, gapBars: extreme)
            FDMEngineConfigure(engine, request.raw)
            _ = FDMEngineStart(engine)
            var output: Float = 0
            FDMEngineRender(engine, &output, 1, 0, 1)
            var event = FDMBeatEvent()
            XCTAssertTrue(FDMEnginePoll(engine, &event))
            let result = PlaybackConfiguration(event.config)
            XCTAssertEqual(result.bpm, Tempo.clamp(extreme))
            XCTAssertEqual(result.beats, BeatPattern(savedBeats: extreme, savedAccent: true).beats)
            XCTAssertEqual(result.gapBars, GapCycle.restoredLength(savedBars: extreme, legacyBeats: nil, beatsPerBar: 4))
            XCTAssertEqual(result.voice, extreme < 0 ? 0 : ClickVoice.allCases.count - 1)
            XCTAssertEqual(result.gap, 0)
            XCTAssertEqual(result.subdivisions, Subdivision.restored(extreme))
        }
    }
}
