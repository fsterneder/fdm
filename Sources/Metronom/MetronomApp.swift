import SwiftUI
import AppKit

@main
@MainActor
struct MetronomApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    @StateObject private var model = Metronome()
    @StateObject private var windows = WindowModes()
    var body: some Scene {
        Window("fdm", id: "instrument") {
            InstrumentView(model: model, windows: windows)
                .background(WindowBridge(windows: windows, model: model))
                .onAppear {
                    lifecycle.model = model
                    lifecycle.windows = windows
                }
                .onReceive(model.$error) { error in
                    if error != nil && windows.isWidgetMode { windows.showInstrument() }
                }
                .environment(\.instrumentTheme, model.theme)
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                command("Start / Stop", .transport, .space)
                command("Tap Tempo", .tap, "t")
                command("Mute / Unmute", .mute, "m")
                command("Accent On / Off", .accent, "a")
                command("Faster", .tempo(1), .upArrow)
                command("Slower", .tempo(-1), .downArrow)
                command("Faster by 10 BPM", .tempo(10), .rightArrow)
                command("Slower by 10 BPM", .tempo(-10), .leftArrow)
                command("Increase Gap", .gap(1), .upArrow, .shift)
                command("Decrease Gap", .gap(-1), .downArrow, .shift)
                command("Next Sound", .sound(1), .rightArrow, .shift)
                command("Previous Sound", .sound(-1), .leftArrow, .shift)
            }
            CommandGroup(after: .windowArrangement) {
                command("Toggle Widget Mode", .widget, .tab)
            }
        }
    }

    private func command(_ title: String, _ action: InstrumentShortcut, _ key: KeyEquivalent,
                         _ modifiers: EventModifiers = []) -> some View {
        Button(title) { action.perform(model: model, windows: windows) }
            .keyboardShortcut(key, modifiers: modifiers)
            .disabled(!action.enabled(model: model, windows: windows))
    }
}

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    weak var model: Metronome?
    weak var windows: WindowModes?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Suppress default window creation when the existing instrument or panel was restored.
        windows?.reopen() != true
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
        windows?.detach()
    }

    // A hidden instrument is normal in widget mode. Quit only on an explicit close.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
