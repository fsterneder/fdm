import SwiftUI
import AppKit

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
enum ThemedDockIcon {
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
