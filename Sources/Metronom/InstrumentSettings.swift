import SwiftUI
import TempoCore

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
