import Foundation
import Combine
import AVFoundation
import TempoCore

@MainActor
final class Metronome: ObservableObject {
    static let beatRange = 1...BeatPattern.maximumBeats
    @Published var bpm: Int { didSet {
        let bounded = Tempo.clamp(bpm)
        if bpm != bounded { bpm = bounded }
        defaults.set(bpm, forKey: "bpm"); updatePlayback()
    } }
    @Published var beats: Int { didSet { defaults.set(beats, forKey: "beats"); updatePlayback() } }
    @Published var accent: Bool {
        didSet { defaults.set(accent, forKey: "accent"); updatePlayback() }
    }
    @Published var gapBars: Int {
        didSet { defaults.set(gapBars, forKey: "gapBars"); updatePlayback() }
    }
    @Published var subdivisions: Int { didSet { defaults.set(subdivisions, forKey: "subdivisions"); updatePlayback() } }
    @Published var sound: Int { didSet { defaults.set(sound, forKey: "sound"); updatePlayback() } }
    @Published var gap: Int {
        didSet { defaults.set(gap, forKey: "gap"); updatePlayback() }
    }
    @Published var theme: InstrumentTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: "theme")
            ThemedDockIcon.apply(theme)
        }
    }
    @Published var isDraggingValue = false
    private var lastAudibleVolume = 0.65
    @Published var volume: Double { didSet {
        if volume > 0 {
            lastAudibleVolume = volume
            defaults.set(volume, forKey: "lastAudibleVolume")
        }
        audio.volume = Float(volume)
        defaults.set(volume, forKey: "volume")
    } }
    @Published private(set) var playing = false
    private struct PlaybackSnapshot {
        let event: RenderedBeat
        let time: TimeInterval
    }
    @Published private var snapshot: PlaybackSnapshot?
    var currentBeat: Int { snapshot?.event.beat ?? -1 }
    var gapBarsRemaining: Int { snapshot?.event.gapBarsRemaining ?? 0 }
    var inSilentBar: Bool { gapBarsRemaining > 0 }
    var beatTime: TimeInterval { snapshot?.time ?? 0 }
    private var activeConfiguration: PlaybackConfiguration {
        playing ? (snapshot?.event.configuration ?? requestedConfiguration) : requestedConfiguration
    }
    var playbackBPM: Int { activeConfiguration.bpm }
    var playbackGapBars: Int { activeConfiguration.gapBars }
    private var hasPlayingBarSequence: Bool {
        playing && (snapshot?.event.cycleAudibleBars ?? 0) > 0
    }
    // Random has no chosen run before Start; its preview uses a shuffle symbol.
    var sequenceAudibleBars: Int {
        hasPlayingBarSequence ? (snapshot?.event.cycleAudibleBars ?? 0) : max(0, gap)
    }
    var sequenceSilentBars: Int {
        hasPlayingBarSequence ? playbackGapBars : gapBars
    }
    var sequenceCurrentBar: Int {
        hasPlayingBarSequence ? (snapshot?.event.cycleBar ?? -1) : -1
    }
    @Published var error: String?
    private let defaults: UserDefaults
    private let audio: PlaybackEngine
    private var timer: Timer?
    private(set) var recovery: Task<Void, Never>?
    private var sleeping = false
    private var epoch: UInt64 = 0
    private var pendingBeat: RenderedBeat?
    private var tapper = TapTempo()
    @Published private(set) var lastTapTime: TimeInterval?
    private var activity: NSObjectProtocol?

    init(defaults: UserDefaults = .standard, audio: PlaybackEngine? = nil) {
        self.audio = audio ?? ContinuousAudio()
        self.defaults = defaults
        defaults.register(defaults: ["bpm": 120, "beats": 4, "subdivisions": 1, "sound": 0, "volume": 0.65])
        bpm = Tempo.clamp(defaults.integer(forKey: "bpm"))
        let pattern = BeatPattern(savedBeats: defaults.integer(forKey: "beats"),
                                  savedAccent: defaults.object(forKey: "accent") as? Bool)
        beats = pattern.beats
        accent = pattern.accent
        gapBars = GapCycle.restoredLength(
            savedBars: defaults.object(forKey: "gapBars") as? Int,
            legacyBeats: defaults.object(forKey: "gapLength") as? Int,
            beatsPerBar: pattern.beats)
        subdivisions = Subdivision.restored(defaults.integer(forKey: "subdivisions"))
        sound = min(ClickVoice.allCases.count - 1, max(0, defaults.integer(forKey: "sound")))
        let savedVolume = min(1, max(0, defaults.double(forKey: "volume")))
        volume = savedVolume
        let savedAudibleVolume = defaults.double(forKey: "lastAudibleVolume")
        lastAudibleVolume = savedVolume > 0 ? savedVolume : (savedAudibleVolume > 0 ? min(1, savedAudibleVolume) : 0.65)
        theme = InstrumentTheme.restored(defaults.string(forKey: "theme"))
        let savedGap = defaults.integer(forKey: "gap")
        gap = GapCycle.options.contains(savedGap) ? savedGap : 0
        self.audio.volume = Float(volume)
        self.audio.onInterruption = { [weak self] event in self?.handle(event) }
        // Persist the migration so a new one-beat meter is never mistaken for legacy No Accent.
        defaults.set(pattern.beats, forKey: "beats")
        defaults.set(pattern.accent, forKey: "accent")
        defaults.set(gapBars, forKey: "gapBars")
    }
    func setBeats(_ value: Int) {
        guard Self.beatRange.contains(value), value != beats else { return }
        beats = value
    }
    func adjustGap(by delta: Int) {
        let index = GapCycle.options.firstIndex(of: gap) ?? 0
        let next = min(GapCycle.options.count - 1, max(0, index + delta))
        let value = GapCycle.options[next]
        if gap != value { gap = value }
    }
    func adjustSound(by delta: Int) {
        let voices = ClickVoice.allCases
        let index = voices.firstIndex(where: { $0.rawValue == sound }) ?? 0
        let next = ((index + delta) % voices.count + voices.count) % voices.count
        let value = voices[next].rawValue
        if sound != value { sound = value }
    }
    func toggle() { playing ? stop() : start() }
    func toggleMute() { volume = volume > 0 ? 0 : lastAudibleVolume }
    func tap() {
        let now = ProcessInfo.processInfo.systemUptime
        lastTapTime = now
        if let tempo = tapper.tap(at: now) { bpm = tempo }
    }
    private var requestedConfiguration: PlaybackConfiguration {
        PlaybackConfiguration(bpm: bpm, beats: beats, subdivisions: subdivisions,
                              voice: sound, accent: accent, gap: gap, gapBars: gapBars)
    }
    private func updatePlayback() { audio.configure(requestedConfiguration) }
    func start() {
        guard !playing, !sleeping else { return }
        error = nil
        beginPlayback()
    }

    private func beginPlayback() {
        updatePlayback()
        do {
            epoch = try audio.start()
            playing = true
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled], reason: "Playing metronome")
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshDisplay() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } catch {
            let action = playing ? "resume" : "start"
            stop()
            self.error = "Audio could not \(action): \(error.localizedDescription)"
        }
    }

    private func handle(_ event: AudioInterruption) {
        switch event {
        case .willSleep:
            sleeping = true
        case .didWake:
            guard sleeping else { return }
            sleeping = false
        case .configurationChanged:
            guard !sleeping else { return }
        }
        guard playing else { return }
        // Keep Stop available while the new output settles. Resume on a fresh downbeat.
        suspendPlayback()
        guard !sleeping else { return }
        recovery = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, let self, self.playing, !self.sleeping else { return }
            self.recovery = nil
            self.beginPlayback()
        }
    }

    private func suspendPlayback() {
        recovery?.cancel()
        recovery = nil
        timer?.invalidate()
        timer = nil
        audio.stop()
        snapshot = nil
        pendingBeat = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
    }

    func stop() {
        playing = false
        suspendPlayback()
    }

    private func refreshDisplay() {
        guard playing, timer != nil else { return }
        let now = mach_absolute_time()
        var latest: RenderedBeat?
        while let event = pendingBeat ?? audio.poll() {
            pendingBeat = nil
            guard event.epoch == epoch else { continue }
            if event.hostTime > now { pendingBeat = event; break }
            latest = event
        }
        if let event = latest {
            let elapsed = AVAudioTime.seconds(forHostTime: now - event.hostTime)
            snapshot = PlaybackSnapshot(event: event, time: Date.timeIntervalSinceReferenceDate - elapsed)
        }
    }
}
