import SwiftUI
import AppKit
import AVFoundation
import Darwin
import TempoCore

@main
@MainActor
struct MetronomApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    @StateObject private var model = Metronome()
    @StateObject private var windows = WindowModes()
    var body: some Scene {
        WindowGroup("fdm") {
            InstrumentView(model: model, showWidget: { windows.showWidget() })
                .background(WindowBridge(windows: windows, model: model))
                .onAppear { lifecycle.model = model }
                .environment(\.instrumentTheme, model.theme)
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)
        .commands {
            // Keep one instrument window; widget mode uses a companion panel.
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button("Start / Stop") { model.toggle() }.keyboardShortcut(.space, modifiers: []).disabled(model.editingTempo)
                Button("Tap Tempo") { model.tap() }.keyboardShortcut("t", modifiers: []).disabled(model.editingTempo)
                Button("Mute / Unmute") { model.toggleMute() }.keyboardShortcut("m", modifiers: []).disabled(model.editingTempo)
                Button("Accent On / Off") { model.accent.toggle() }.keyboardShortcut("a", modifiers: []).disabled(model.editingTempo)
                Button("Faster") { model.bpm += 1 }.keyboardShortcut(.upArrow, modifiers: []).disabled(model.editingTempo)
                Button("Slower") { model.bpm -= 1 }.keyboardShortcut(.downArrow, modifiers: []).disabled(model.editingTempo)
                Button("Faster by 10 BPM") { model.bpm += 10 }.keyboardShortcut(.rightArrow, modifiers: []).disabled(model.editingTempo)
                Button("Slower by 10 BPM") { model.bpm -= 10 }.keyboardShortcut(.leftArrow, modifiers: []).disabled(model.editingTempo)
                Button("Increase Gap") { model.adjustGap(by: 1) }
                    .keyboardShortcut(.upArrow, modifiers: [.shift])
                    .disabled(windows.isWidgetMode || model.editingTempo || model.gap == GapCycle.random)
                Button("Decrease Gap") { model.adjustGap(by: -1) }
                    .keyboardShortcut(.downArrow, modifiers: [.shift])
                    .disabled(windows.isWidgetMode || model.editingTempo || model.gap == 0)
                Button("Next Sound") { model.adjustSound(by: 1) }
                    .keyboardShortcut(.rightArrow, modifiers: [.shift])
                    .disabled(windows.isWidgetMode || model.editingTempo)
                Button("Previous Sound") { model.adjustSound(by: -1) }
                    .keyboardShortcut(.leftArrow, modifiers: [.shift])
                    .disabled(windows.isWidgetMode || model.editingTempo)
            }
            CommandGroup(after: .windowArrangement) {
                Button("Toggle Widget Mode") { windows.toggle() }
                    .keyboardShortcut(.tab, modifiers: [])
                    .disabled(model.editingTempo)
            }
        }
    }
}

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    weak var model: Metronome?

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
    }

    // A hidden instrument is normal in widget mode. Quit only on an explicit close.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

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
    @Published var editingTempo = false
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


enum InstrumentTheme: String, CaseIterable {
    case charcoal, blue, dracula, everforest, nord, gruvbox, solarizedLight, desert, paperColorLight, peachpuff, tokyoNight, zenwritten
    var name: String {
        switch self {
        case .charcoal: return "Default"
        case .blue: return "Blue"
        case .everforest: return "Everforest"
        case .zenwritten: return "Zenwritten"
        case .dracula: return "Dracula"
        case .nord: return "Nord"
        case .gruvbox: return "Gruvbox"
        case .solarizedLight: return "Solarized Light"
        case .desert: return "Desert"
        case .paperColorLight: return "PaperColor Light"
        case .peachpuff: return "Peachpuff"
        case .tokyoNight: return "Tokyo Night"
        }
    }
    static var ordered: [InstrumentTheme] {
        [.charcoal] + allCases.filter { $0 != .charcoal }.sorted { $0.name < $1.name }
    }
    static func restored(_ value: String?) -> InstrumentTheme {
        if let value, let theme = InstrumentTheme(rawValue: value) { return theme }
        // Migrate preferences from the first, generic palette set.
        switch value {
        case "default": return .charcoal
        case "solarizedDark": return .solarizedLight
        case "midnight": return .nord
        case "forest": return .gruvbox
        case "burgundy": return .dracula
        case "white", "githubLight": return .paperColorLight
        case "monokai": return .dracula
        default: return .charcoal
        }
    }
    var isLight: Bool { self == .solarizedLight || self == .paperColorLight || self == .peachpuff }
    var colorScheme: ColorScheme { isLight ? .light : .dark }
    var palette: InstrumentPalette { InstrumentPalette(theme: self) }
}

// All themes use the same modern theme color hierarchy.
// The other surfaces, borders, and disabled states derive from these roles.
private struct ThemeColors {
    let background: UInt32
    let neutral: UInt32
    let tempo: UInt32
    let beat: UInt32
    let gap: UInt32
    let playingBeat: UInt32
    let action: UInt32
}

struct InstrumentPalette {
    let theme: InstrumentTheme
    private var colors: ThemeColors {
        switch theme {
        case .charcoal: return ThemeColors(background: 0x17191B, neutral: 0xF8F6F0, tempo: 0xF8F6F0, beat: 0xF8F6F0, gap: 0xF8F6F0, playingBeat: 0x70A5FF, action: 0xFF8370)
        case .blue: return ThemeColors(background: 0x000087, neutral: 0xFFD700, tempo: 0xFFD700, beat: 0xFFA500, gap: 0xD787D7, playingBeat: 0x5FFFFF, action: 0x00FF00)
        case .everforest: return ThemeColors(background: 0x2D353B, neutral: 0xD3C6AA, tempo: 0xA7C080, beat: 0xDBBC7F, gap: 0xD699B6, playingBeat: 0x7FBBB3, action: 0xE67E80)
        case .zenwritten: return ThemeColors(background: 0x191919, neutral: 0xBBBBBB, tempo: 0xBBBBBB, beat: 0x9E9E9E, gap: 0x939393, playingBeat: 0xC9C9C9, action: 0x8B8B8B)
        case .dracula: return ThemeColors(background: 0x282A36, neutral: 0xF8F8F2, tempo: 0xBD93F9, beat: 0xFFB86C, gap: 0xFF79C6, playingBeat: 0x8BE9FD, action: 0x50FA7B)
        case .nord: return ThemeColors(background: 0x2E3440, neutral: 0xECEFF4, tempo: 0x88C0D0, beat: 0xB48EAD, gap: 0xEBCB8B, playingBeat: 0x8FBCBB, action: 0xA3BE8C)
        case .gruvbox: return ThemeColors(background: 0x282828, neutral: 0xEBDBB2, tempo: 0xFABD2F, beat: 0xFE8019, gap: 0xD3869B, playingBeat: 0x8EC07C, action: 0xB8BB26)
        case .solarizedLight: return ThemeColors(background: 0xFDF6E3, neutral: 0x586E75, tempo: 0x268BD2, beat: 0xCB4B16, gap: 0xD33682, playingBeat: 0x6C71C4, action: 0x168A81)
        case .desert: return ThemeColors(background: 0x333333, neutral: 0xFFFFFF, tempo: 0xFFA0A0, beat: 0xF0E68C, gap: 0xDDA0DD, playingBeat: 0x98FB98, action: 0x87CEEB)
        case .paperColorLight: return ThemeColors(background: 0xEEEEEE, neutral: 0x444444, tempo: 0x005F87, beat: 0xAF0000, gap: 0x875FAF, playingBeat: 0x008787, action: 0x5F8700)
        case .peachpuff: return ThemeColors(background: 0xFFDAB9, neutral: 0x000000, tempo: 0xA52A2A, beat: 0xC00058, gap: 0x6A5ACD, playingBeat: 0x008080, action: 0x2E6F40)
        case .tokyoNight: return ThemeColors(background: 0x1A1B26, neutral: 0xC0CAF5, tempo: 0xFF9E64, beat: 0x7AA2F7, gap: 0xBB9AF7, playingBeat: 0x7DCFFF, action: 0x9ECE6A)
        }
    }
    private func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }
    var background: Color { color(colors.background) }
    var neutral: Color { color(colors.neutral) }
    var tempo: Color { color(colors.tempo) }
    var beat: Color { color(colors.beat) }
    var gap: Color { color(colors.gap) }
    var playingBeat: Color { color(colors.playingBeat) }
    var hasDistinctBeatAccent: Bool { colors.action != colors.playingBeat }
    var action: Color { color(colors.action) }
    private func surface(_ amount: Double) -> Color {
        func channel(_ shift: UInt32) -> Double {
            let base = Double((colors.background >> shift) & 255)
            let foreground = Double((colors.neutral >> shift) & 255)
            return (base + (foreground - base) * amount) / 255
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
    var recess: Color { surface(0.035) }
    var fieldBorder: Color { neutral.opacity(0.12) }
}

private struct InstrumentThemeKey: EnvironmentKey {
    static let defaultValue: InstrumentTheme = .charcoal
}

extension EnvironmentValues {
    var instrumentTheme: InstrumentTheme {
        get { self[InstrumentThemeKey.self] }
        set { self[InstrumentThemeKey.self] = newValue }
    }
}


@MainActor
private enum ThemedDockIcon {
    static func apply(_ theme: InstrumentTheme) {
        let palette = theme.palette
        let colors = InstrumentIconColors(
            background: NSColor(palette.background),
            neutral: NSColor(palette.neutral),
            accent: palette.hasDistinctBeatAccent ? NSColor(palette.action) : nil,
            playingBeat: NSColor(palette.playingBeat)
        )
        NSApp.applicationIconImage = InstrumentIconArtwork.make(colors: colors)
    }
}

private struct SettingsFieldLabel: View {
    @Environment(\.instrumentTheme) private var theme
    let title: String
    let value: String
    var showsChevron = false
    var highlighted = false

    var body: some View {
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: 9)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 8, weight: .semibold)).tracking(1)
                .foregroundColor(palette.neutral.opacity(0.65))
            HStack(spacing: 6) {
                Text(value)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(palette.neutral.opacity(0.92))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if showsChevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(palette.neutral.opacity(0.65))
                }
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .leading)
        .background(palette.recess, in: shape)
        .overlay {
            shape.strokeBorder(highlighted ? palette.action : palette.fieldBorder)
                .animation(highlighted ? nil : .easeOut(duration: 0.1), value: highlighted)
        }
        .contentShape(shape)
    }
}

struct DropdownChoice {
    let id: String
    let label: String
}

// A SwiftUI button renders the complete label. AppKit supplies only the popup
// menu, avoiding macOS Menu styles reducing a custom label to its first Text.
@MainActor
struct ChoiceDropdown: View {
    @StateObject private var presenter = ChoiceMenuPresenter()
    let title: String
    let selectedID: String
    let selectedLabel: String
    let options: [DropdownChoice]
    let onSelect: (String) -> Void
    var body: some View {
        Button {
            presenter.show(options: options, selectedID: selectedID, onSelect: onSelect)
        } label: {
            SettingsFieldLabel(title: title, value: selectedLabel, showsChevron: true)
        }
        .buttonStyle(.plain)
        .background(ChoiceMenuAnchor(presenter: presenter))
        .accessibilityLabel(title)
        .accessibilityValue(selectedLabel)
    }
}

@MainActor
final class ChoiceMenuPresenter: NSObject, ObservableObject {
    weak var anchor: NSView?
    private var selection: ((String) -> Void)?
    func show(options: [DropdownChoice], selectedID: String, onSelect: @escaping (String) -> Void) {
        guard let anchor, anchor.window != nil else { return }
        let menu = NSMenu()
        menu.minimumWidth = anchor.bounds.width
        for option in options {
            let item = NSMenuItem(title: option.label, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.id
            item.state = option.id == selectedID ? .on : .off
            menu.addItem(item)
        }
        selection = onSelect
        let y = anchor.isFlipped ? anchor.bounds.maxY + 4 : anchor.bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: anchor)
        selection = nil
    }
    @objc private func choose(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { selection?(id) }
    }
}

@MainActor
struct ChoiceMenuAnchor: NSViewRepresentable {
    let presenter: ChoiceMenuPresenter
    func makeNSView(context: Context) -> ChoiceAnchorView {
        let view = ChoiceAnchorView()
        presenter.anchor = view
        return view
    }
    func updateNSView(_ nsView: ChoiceAnchorView, context: Context) { presenter.anchor = nsView }
}

@MainActor
final class ChoiceAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor
struct InstrumentView: View {
    @ObservedObject var model: Metronome
    var showWidget: () -> Void
    @State private var showingSettings = false
    private var palette: InstrumentPalette { model.theme.palette }
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ModernReadout(model: model)
                .frame(width: DisplayGeometry.width, height: DisplayGeometry.mainHeight)
            controls
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 24)
        .background(palette.background, ignoresSafeAreaEdges: [])
        .preferredColorScheme(model.theme.colorScheme)
        .alert("Audio unavailable", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
    private var controls: some View {
        VStack(spacing: 12) {
            Button(action: showWidget) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 18, weight: .medium)).frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.neutral)
            .help("Widget mode (Tab or \\)").accessibilityLabel("Enter widget mode")
            Button { showingSettings.toggle() } label: {
                Image(systemName: "gearshape").font(.system(size: 17, weight: .medium))
                    .frame(width: 36, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.neutral)
            .help("Settings").accessibilityLabel("Settings")
            .popover(isPresented: $showingSettings, arrowEdge: .leading) {
                InstrumentSettings(model: model)
                    .environment(\.instrumentTheme, model.theme)
                    .preferredColorScheme(model.theme.colorScheme)
            }
            Button { model.accent.toggle() } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(palette.neutral.opacity(model.accent ? 1 : 0.45))
                    .frame(width: 36, height: 32).contentShape(Rectangle())
                    .overlay(alignment: .trailing) {
                        Circle().fill(model.accent ? palette.action : Color.clear)
                            .frame(width: 4, height: 4).padding(.trailing, 1)
                    }
            }
            .buttonStyle(.plain)
            .help(model.accent ? "Turn first-beat accent off (A)" : "Turn first-beat accent on (A)")
            .accessibilityLabel("First-beat accent")
            .accessibilityValue(model.accent ? "On" : "Off")
            Button { model.toggleMute() } label: {
                Image(systemName: model.volume == 0 ? "speaker.slash" : "speaker.wave.2")
                    .font(.system(size: 17, weight: .medium)).frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.neutral)
            .help(model.volume == 0 ? "Unmute (M)" : "Mute (M)")
            .accessibilityLabel(model.volume == 0 ? "Unmute" : "Mute")
            Button { model.toggle() } label: {
                Image(systemName: model.playing ? "stop.fill" : "play.fill")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 36, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.action)
            .help("Start / Stop (Space)")
            .accessibilityLabel(model.playing ? "Stop metronome" : "Start metronome")
        }
        .frame(width: 36, height: DisplayGeometry.mainHeight)
    }
}

@MainActor
struct InstrumentSettings: View {
    @ObservedObject var model: Metronome
    @State private var tapHighlighted = false
    private var palette: InstrumentPalette { model.theme.palette }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings").font(.system(size: 15, weight: .semibold))
                .foregroundColor(palette.neutral)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    tapButton
                    gapBarsSelector
                }
                HStack(spacing: 8) {
                    soundSelector
                    themeSelector
                }
            }
            HStack(spacing: 10) {
                Button { model.toggleMute() } label: {
                    Image(systemName: model.volume == 0 ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 12))
                        .foregroundColor(palette.neutral)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .help(model.volume == 0 ? "Unmute (M)" : "Mute (M)")
                .accessibilityLabel(model.volume == 0 ? "Unmute" : "Mute")
                Slider(value: $model.volume, in: 0...1)
                    .tint(palette.action).controlSize(.small).accessibilityLabel("Volume")
            }
        }
        .padding(16).frame(width: 300)
        .background(palette.background)
    }

    private var tapButton: some View {
        Button { model.tap() } label: {
            SettingsFieldLabel(title: "TAP TEMPO", value: "\(model.bpm) BPM", highlighted: tapHighlighted)
        }
        .buttonStyle(.plain)
        .help("Tap tempo (T)")
        .accessibilityLabel("Tap tempo")
        .accessibilityValue("\(model.bpm) beats per minute")
        .task(id: model.lastTapTime) {
            // Every tap gets feedback, even before a tempo is known or when BPM stays the same.
            guard let lastTap = model.lastTapTime, ProcessInfo.processInfo.systemUptime - lastTap < 0.1 else {
                tapHighlighted = false
                return
            }
            tapHighlighted = true
            try? await Task.sleep(for: .milliseconds(90))
            if !Task.isCancelled { tapHighlighted = false }
        }
    }

    private var gapBarsSelector: some View {
        ChoiceDropdown(
            title: "GAP LENGTH", selectedID: String(model.gapBars),
            selectedLabel: "\(model.gapBars) \(model.gapBars == 1 ? "bar" : "bars")",
            options: GapCycle.lengthOptions.map {
                DropdownChoice(id: String($0), label: "\($0) \($0 == 1 ? "bar" : "bars")")
            }
        ) { id in
            if let length = Int(id), GapCycle.lengthOptions.contains(length), model.gapBars != length {
                model.gapBars = length
            }
        }
    }

    private var soundSelector: some View {
        ChoiceDropdown(
            title: "SOUND", selectedID: String(model.sound),
            selectedLabel: (ClickVoice(rawValue: model.sound) ?? .click).name,
            options: ClickVoice.allCases.map { DropdownChoice(id: String($0.rawValue), label: $0.name) }
        ) { id in
            if let sound = Int(id) { model.sound = sound }
        }
    }

    private var themeSelector: some View {
        ChoiceDropdown(
            title: "THEME", selectedID: model.theme.rawValue,
            selectedLabel: model.theme.name,
            options: InstrumentTheme.ordered.map { DropdownChoice(id: $0.rawValue, label: $0.name) }
        ) { id in
            if let theme = InstrumentTheme(rawValue: id) { model.theme = theme }
        }
    }


}

// Route transport and tempo shortcuts before focused controls consume them.
// This monitor is local to this app and does not require accessibility permission.
@MainActor
final class WindowModes: ObservableObject {
    // Retain the instrument so it can always be restored after being hidden.
    private var mainWindow: NSWindow?
    private enum Mode { case instrument, widget }
    @Published private var mode: Mode = .instrument
    var isWidgetMode: Bool { mode == .widget }
    private weak var model: Metronome?
    private var widget: TempoPanel?
    private var keyMonitor: Any?
    private var closeObserver: NSObjectProtocol?

    func attach(window: NSWindow, model: Metronome) {
        guard mainWindow !== window else { return }
        mainWindow = window
        window.isReleasedWhenClosed = false
        self.model = model
        // Apply the saved theme on launch; later theme changes refresh the Dock immediately.
        ThemedDockIcon.apply(model.theme)
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.mode == .instrument else { return }
                self.model?.stop()
                self.widget?.orderOut(nil)
                NSApp.terminate(nil)
            }
        }
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.model?.editingTempo != true,
                  event.window === self.mainWindow || event.window === self.widget
            else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            // Match the typed backslash character, including layouts that use Option for it.
            if event.characters == "\\", modifiers.intersection([.command, .control]).isEmpty {
                if !event.isARepeat { self.toggle() }
                return nil
            }
            if modifiers == [.shift] {
                // Consume disabled shortcuts before menu or focus handling sees them.
                if self.isWidgetMode && [123, 124, 125, 126].contains(event.keyCode) { return nil }
                switch event.keyCode {
                case 126: self.model?.adjustGap(by: 1)
                case 125: self.model?.adjustGap(by: -1)
                case 124: self.model?.adjustSound(by: 1)
                case 123: self.model?.adjustSound(by: -1)
                default: return event
                }
                return nil
            }
            guard modifiers.isEmpty else { return event }
            if event.charactersIgnoringModifiers?.lowercased() == "a" {
                if !event.isARepeat { self.model?.accent.toggle() }
                return nil
            }
            if event.charactersIgnoringModifiers?.lowercased() == "m" {
                if !event.isARepeat { self.model?.toggleMute() }
                return nil
            }
            switch event.keyCode {
            case 48: // Tab switches window mode before focus navigation consumes it.
                if !event.isARepeat { self.toggle() }
            case 49: // Space overrides focused button activation.
                if !event.isARepeat { self.model?.toggle() }
            case 123: // Left overrides a focused slider or picker.
                self.model?.bpm -= 10
            case 124: // Right
                self.model?.bpm += 10
            case 126: // Up
                self.model?.bpm += 1
            case 125: // Down
                self.model?.bpm -= 1
            default:
                return event
            }
            return nil
        }
    }

    func toggle() {
        if mode == .widget { showInstrument() } else { showWidget() }
    }

    func showWidget() {
        guard let model, let mainWindow else { return }
        if widget == nil {
            let panel = TempoPanel(
                contentRect: NSRect(x: 0, y: 0, width: DisplayGeometry.widgetWidth, height: DisplayGeometry.widgetHeight),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            panel.title = "fdm Tempo"
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.isMovableByWindowBackground = true
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.contentView = NSHostingView(rootView: TempoWidget(
                model: model, showInstrument: { [weak self] in self?.showInstrument() }
            ))
            widget = panel
            let topLeft = NSPoint(x: mainWindow.frame.minX, y: mainWindow.frame.maxY)
            panel.setFrameTopLeftPoint(topLeft)
        }
        // Show the replacement before hiding the instrument: never leave no visible window.
        mode = .widget
        widget?.makeKeyAndOrderFront(nil)
        mainWindow.orderOut(nil)
    }

    func showInstrument() {
        guard let mainWindow else { return }
        mainWindow.makeKeyAndOrderFront(nil)
        mode = .instrument
        widget?.orderOut(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@MainActor
final class TempoPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
struct TempoWidget: View {
    @ObservedObject var model: Metronome
    private var palette: InstrumentPalette { model.theme.palette }
    var showInstrument: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            CompactReadout(model: model)
            HStack(spacing: 2) {
                Button { model.toggleMute() } label: {
                    controlSymbol(model.volume == 0 ? "speaker.slash" : "speaker.wave.2")
                }
                .buttonStyle(.plain).foregroundColor(palette.neutral.opacity(0.8))
                .help(model.volume == 0 ? "Unmute (M)" : "Mute (M)")
                .accessibilityLabel(model.volume == 0 ? "Unmute" : "Mute")
                .accessibilityValue(model.volume == 0 ? "Muted" : "Sound on")
                Button(action: showInstrument) {
                    controlSymbol("arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.plain).foregroundColor(palette.neutral.opacity(0.8))
                .help("Return to fdm (Tab or \\)")
                .accessibilityLabel("Return to full fdm window")
            }
            .frame(width: 46, height: 32)
        }
        .padding(.horizontal, 12)
        .frame(width: DisplayGeometry.widgetWidth / DisplayGeometry.widgetScale,
               height: DisplayGeometry.widgetHeight / DisplayGeometry.widgetScale)
        .background(palette.background,
                    in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(palette.neutral.opacity(0.10)))
        .scaleEffect(DisplayGeometry.widgetScale)
        .frame(width: DisplayGeometry.widgetWidth, height: DisplayGeometry.widgetHeight)
        .contextMenu {
            Button(model.playing ? "Stop" : "Start") { model.toggle() }
            Button("Tap Tempo") { model.tap() }
            Divider()
            Button("Show Full fdm") { showInstrument() }
                .keyboardShortcut(.tab, modifiers: [])
                    .disabled(model.editingTempo)
            Divider()
            Button("Quit fdm") { model.stop(); NSApp.terminate(nil) }
        }
        .environment(\.instrumentTheme, model.theme)
        .help("Drag the background to move. Click expand to return to fdm.")
        .preferredColorScheme(model.theme.colorScheme)
    }
    private func controlSymbol(_ name: String) -> some View {
        Image(systemName: name)
            .resizable().scaledToFit()
            .font(.system(size: 12, weight: .medium))
            .frame(height: 12)
            .frame(width: 22, height: 28, alignment: .center)
            .contentShape(Rectangle())
    }
}

@MainActor
struct WindowBridge: NSViewRepresentable {
    let windows: WindowModes
    @ObservedObject var model: Metronome
    func makeNSView(context: Context) -> WindowAttachment {
        let view = WindowAttachment()
        view.onWindow = { window in
            window.backgroundColor = NSColor(model.theme.palette.background)
            windows.attach(window: window, model: model)
        }
        return view
    }
    func updateNSView(_ nsView: WindowAttachment, context: Context) {
        nsView.window?.backgroundColor = NSColor(model.theme.palette.background)
    }
}

@MainActor
final class WindowAttachment: NSView {
    var onWindow: ((NSWindow) -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { onWindow?(window) }
    }
}

