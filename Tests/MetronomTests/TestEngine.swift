@testable import Metronom

@MainActor
final class TestEngine: PlaybackEngine {
    var volume: Float = 0
    var configuration: PlaybackConfiguration?
    func configure(_ configuration: PlaybackConfiguration) { self.configuration = configuration }
    func start() throws -> UInt64 { 1 }
    func stop() {}
    func poll() -> RenderedBeat? { nil }
}
