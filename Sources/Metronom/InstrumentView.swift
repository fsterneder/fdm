import SwiftUI
import AppKit

@MainActor
struct InstrumentView: View {
    @ObservedObject var model: Metronome
    @ObservedObject var windows: WindowModes
    private var palette: InstrumentPalette { model.theme.palette }
    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            InstrumentReadout(model: model)
                .frame(width: DisplayGeometry.width, height: DisplayGeometry.mainHeight)
            controls
        }
        .padding(.leading, 28).padding(.trailing, 20).padding(.top, 20).padding(.bottom, 18)
        .background(palette.background, ignoresSafeAreaEdges: [])
        .preferredColorScheme(model.theme.colorScheme)
        .alert("Audio unavailable", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
    private var controls: some View {
        VStack(spacing: 7) {
            Button(action: windows.showWidget) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 18, weight: .medium)).frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.neutral)
            .help("Widget mode (Tab or \\)").accessibilityLabel("Enter widget mode")
            Button { windows.showingSettings.toggle() } label: {
                Image(systemName: "gearshape").font(.system(size: 17, weight: .medium))
                    .frame(width: 36, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundColor(palette.neutral)
            .help("Settings").accessibilityLabel("Settings")
            .popover(isPresented: $windows.showingSettings, arrowEdge: .leading) {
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
        .frame(width: 36, height: DisplayGeometry.mainHeight, alignment: .top)
    }
}
