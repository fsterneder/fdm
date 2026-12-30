import SwiftUI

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
                    .disabled(model.isDraggingValue)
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
