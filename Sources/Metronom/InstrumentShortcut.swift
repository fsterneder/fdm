import AppKit
import Carbon.HIToolbox
import TempoCore

/// Both the menu and the local monitor use the same actions and availability rules.
enum InstrumentShortcut: Equatable {
    case transport, tap, mute, accent, widget
    case tempo(Int), gap(Int), sound(Int)

    init?(event: NSEvent) {
        self.init(code: Int(event.keyCode), characters: event.characters ?? "", flags: event.modifierFlags)
    }

    init?(code: Int, characters: String, flags: NSEvent.ModifierFlags) {
        let modifiers = flags.intersection([.command, .control, .option, .shift])
        // Some keyboard layouts require Option to type a backslash.
        if characters == "\\" && modifiers.intersection([.command, .control]).isEmpty {
            self = .widget
            return
        }
        if modifiers == .shift {
            switch code {
            case kVK_UpArrow: self = .gap(1)
            case kVK_DownArrow: self = .gap(-1)
            case kVK_RightArrow: self = .sound(1)
            case kVK_LeftArrow: self = .sound(-1)
            default: return nil
            }
            return
        }
        guard modifiers.isEmpty else { return nil }
        switch code {
        case kVK_Tab: self = .widget
        case kVK_Space: self = .transport
        case kVK_LeftArrow: self = .tempo(-10)
        case kVK_RightArrow: self = .tempo(10)
        case kVK_UpArrow: self = .tempo(1)
        case kVK_DownArrow: self = .tempo(-1)
        default:
            switch characters.lowercased() {
            case "a": self = .accent
            case "m": self = .mute
            case "t": self = .tap
            default: return nil
            }
        }
    }

    var repeats: Bool {
        switch self {
        case .tempo, .gap, .sound: return true
        default: return false
        }
    }

    @MainActor func enabled(model: Metronome, windows: WindowModes) -> Bool {
        guard !model.isDraggingValue, model.error == nil else { return false }
        if windows.showingSettings { return self == .tap }
        switch self {
        case .gap(let step):
            return !windows.isWidgetMode && model.gap != (step > 0 ? GapCycle.random : 0)
        case .sound: return !windows.isWidgetMode
        default: return true
        }
    }

    @MainActor func perform(model: Metronome, windows: WindowModes) {
        switch self {
        case .transport: model.toggle()
        case .tap: model.tap()
        case .mute: model.toggleMute()
        case .accent: model.accent.toggle()
        case .widget: windows.toggle()
        case .tempo(let step): model.bpm += step
        case .gap(let step): model.adjustGap(by: step)
        case .sound(let step): model.adjustSound(by: step)
        }
    }
}
