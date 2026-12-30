import AVFoundation
import AppKit
import Combine
import Darwin
import RealtimeAudio
import TempoCore

struct PlaybackConfiguration {
    var bpm: Int
    var beats: Int
    var subdivisions: Int
    var voice: Int
    var accent: Bool
    var gap: Int
    var gapBars: Int

    var raw: FDMConfig {
        FDMConfig(bpm: UInt32(clamping: bpm), beats: UInt32(clamping: beats), subdivisions: Int32(clamping: subdivisions),
                  voice: UInt32(clamping: voice), accent: accent, gap: Int32(clamping: gap), gapBars: UInt32(clamping: gapBars))
    }
    init(bpm: Int, beats: Int, subdivisions: Int, voice: Int, accent: Bool, gap: Int, gapBars: Int) {
        self.bpm = bpm; self.beats = beats; self.subdivisions = subdivisions
        self.voice = voice; self.accent = accent; self.gap = gap; self.gapBars = gapBars
    }
    init(_ raw: FDMConfig) {
        self.init(bpm: Int(raw.bpm), beats: Int(raw.beats), subdivisions: Int(raw.subdivisions),
                  voice: Int(raw.voice), accent: raw.accent, gap: Int(raw.gap), gapBars: Int(raw.gapBars))
    }
}

struct RenderedBeat {
    let epoch: UInt64
    let hostTime: UInt64
    let beat: Int
    let gapBarsRemaining: Int
    let cycleAudibleBars: Int
    let cycleBar: Int
    let configuration: PlaybackConfiguration
}

enum AudioInterruption {
    case configurationChanged, willSleep, didWake
}

private enum AudioFailure: LocalizedError {
    case allocation, samples, format, noOutput

    var errorDescription: String? {
        switch self {
        case .allocation: return "Could not allocate the audio engine."
        case .samples: return "Could not load the click sounds."
        case .format: return "Could not create the playback format."
        case .noOutput: return "Select an available sound output in System Settings and try again."
        }
    }
}

// The render callback captures only this immutable owner. All shared transport
// state lives behind C11 atomics; clip memory is immutable once rendering starts.
private final class AudioRenderState: @unchecked Sendable {
    let pointer: OpaquePointer
    init(sampleRate: Double) throws {
        guard let engine = FDMEngineCreate(sampleRate, UInt32.random(in: 1...UInt32.max)) else {
            throw AudioFailure.allocation
        }
        // Transfer ownership only after every voice has loaded.
        var loadedAll = false
        defer { if !loadedAll { FDMEngineDestroy(engine) } }
        for voice in ClickVoice.allCases {
            for kind in 0...2 {
                let samples = voice.samples(kind: kind, sampleRate: sampleRate)
                let loaded = samples.withUnsafeBufferPointer {
                    FDMEngineSetVoice(engine, UInt32(voice.rawValue), UInt32(kind), $0.baseAddress, UInt32($0.count))
                }
                guard loaded else { throw AudioFailure.samples }
            }
        }
        pointer = engine
        loadedAll = true
    }
    deinit { FDMEngineDestroy(pointer) }
}

@MainActor
protocol PlaybackEngine: AnyObject {
    var onInterruption: ((AudioInterruption) -> Void)? { get set }
    var volume: Float { get set }
    func configure(_ configuration: PlaybackConfiguration)
    func start() throws -> UInt64
    func stop()
    func poll() -> RenderedBeat?
}

@MainActor
final class ContinuousAudio: PlaybackEngine {
    var onInterruption: ((AudioInterruption) -> Void)?
    private var engine: AVAudioEngine?
    private var state: AudioRenderState?
    private var engineObserver: AnyCancellable?
    private var sleepObservers = Set<AnyCancellable>()
    private var configuration: PlaybackConfiguration?
    var volume: Float = 1 {
        didSet { engine?.mainMixerNode.outputVolume = volume }
    }

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for (name, event) in [(NSWorkspace.willSleepNotification, AudioInterruption.willSleep),
                              (NSWorkspace.didWakeNotification, .didWake)] {
            center.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.onInterruption?(event) }
                .store(in: &sleepObservers)
        }
    }

    func configure(_ configuration: PlaybackConfiguration) {
        self.configuration = configuration
        if let state { FDMEngineConfigure(state.pointer, configuration.raw) }
    }

    func start() throws -> UInt64 {
        // Rebuild the graph against the current default device. The mixer converts
        // the fixed source rate to the device rate, including after a route change.
        let engine = AVAudioEngine()
        let output = engine.outputNode.outputFormat(forBus: 0)
        guard output.sampleRate > 0, output.channelCount > 0 else { throw AudioFailure.noOutput }
        let rate = 48_000.0
        let renderState: AudioRenderState
        if let state { renderState = state }
        else {
            renderState = try AudioRenderState(sampleRate: rate)
            state = renderState
        }
        if let configuration { FDMEngineConfigure(renderState.pointer, configuration.raw) }
        let ticksPerFrame = Double(AVAudioTime.hostTime(forSeconds: 1)) / rate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
            throw AudioFailure.format
        }
        let source = AVAudioSourceNode(format: format) { isSilence, timestamp, frames, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let data = buffers.first?.mData else { return noErr }
            let hostTime = timestamp.pointee.mFlags.contains(.hostTimeValid)
                ? timestamp.pointee.mHostTime : mach_absolute_time()
            isSilence.pointee = false
            FDMEngineRender(renderState.pointer, data.assumingMemoryBound(to: Float.self),
                            frames, hostTime, ticksPerFrame)
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = volume
        self.engine = engine
        // Never tear down the graph on the audio notification queue. A delayed
        // notification from a replaced graph must not interrupt its successor.
        engineObserver = NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange, object: engine)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak engine] _ in
                guard let self, let engine, self.engine === engine, !engine.isRunning else { return }
                self.onInterruption?(.configurationChanged)
            }
        var old = FDMBeatEvent()
        while FDMEnginePoll(renderState.pointer, &old) {}
        let epoch = FDMEngineStart(renderState.pointer)
        do {
            try engine.start()
            return epoch
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        engineObserver = nil
        if let state { FDMEngineStop(state.pointer) }
        engine?.stop()
        engine = nil
    }

    func poll() -> RenderedBeat? {
        guard let state else { return nil }
        var event = FDMBeatEvent()
        guard FDMEnginePoll(state.pointer, &event) else { return nil }
        return RenderedBeat(epoch: event.epoch, hostTime: event.hostTime,
                            beat: Int(event.beat), gapBarsRemaining: Int(event.gapBarsRemaining),
                            cycleAudibleBars: Int(event.cycleAudibleBars), cycleBar: Int(event.cycleBar),
                            configuration: PlaybackConfiguration(event.config))
    }
}

