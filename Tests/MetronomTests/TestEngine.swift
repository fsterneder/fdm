@testable import Metronom

@MainActor
final class TestEngine: PlaybackEngine {
    enum Failure: Error { case noDevice }
    var onInterruption: ((AudioInterruption) -> Void)?
    var failNextStart = false
    var starts: UInt64 = 0
    var running = false
    var volume: Float = 0
    var configuration: PlaybackConfiguration?
    func configure(_ configuration: PlaybackConfiguration) { self.configuration = configuration }
    func start() throws -> UInt64 {
        starts += 1
        if failNextStart {
            failNextStart = false
            throw Failure.noDevice
        }
        running = true
        return starts
    }
    func stop() { running = false }
    func poll() -> RenderedBeat? { nil }
}
