import SwiftUI
import AppKit

// Route transport and tempo shortcuts before focused controls consume them.
// This monitor is local to this app and does not require accessibility permission.
@MainActor
final class WindowModes: ObservableObject {
    // Retain the instrument so it can always be restored after being hidden.
    private var mainWindow: NSWindow?
    private enum Mode { case instrument, widget }
    @Published private var mode: Mode = .instrument
    var isWidgetMode: Bool { mode == .widget }
    @Published var showingSettings = false
    private static let widgetOriginXKey = "widgetOriginX"
    private static let widgetOriginYKey = "widgetOriginY"
    private let defaults: UserDefaults
    private weak var model: Metronome?
    private var widget: TempoPanel?
    private var keyMonitor: Any?
    private var closeObserver: NSObjectProtocol?
    private var moveObserver: NSObjectProtocol?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var savedWidgetOrigin: CGPoint? {
        guard let x = defaults.object(forKey: Self.widgetOriginXKey) as? Double,
              let y = defaults.object(forKey: Self.widgetOriginYKey) as? Double,
              x.isFinite, y.isFinite else { return nil }
        return CGPoint(x: x, y: y)
    }

    func saveWidgetOrigin(_ origin: CGPoint) {
        guard origin.x.isFinite, origin.y.isFinite else { return }
        defaults.set(Double(origin.x), forKey: Self.widgetOriginXKey)
        defaults.set(Double(origin.y), forKey: Self.widgetOriginYKey)
    }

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
            guard let self, let model = self.model, let window = event.window,
                  window === self.mainWindow || window === self.widget || self.showingSettings,
                  let action = InstrumentShortcut(event: event) else { return event }
            // Let the popover handle focus navigation, sliders and buttons normally.
            if self.showingSettings && action != .tap { return event }
            if action.enabled(model: model, windows: self) && (!event.isARepeat || action.repeats) {
                action.perform(model: model, windows: self)
            }
            return nil
        }
    }

    func detach() {
        if let widget { saveWidgetOrigin(widget.frame.origin) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        keyMonitor = nil
        closeObserver = nil
        moveObserver = nil
        widget?.orderOut(nil)
        widget = nil
        mainWindow = nil
        model = nil
    }

    func reopen() -> Bool {
        guard let window = isWidgetMode ? widget : mainWindow else { return false }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if isWidgetMode { restoreWidgetPosition() }
        window.makeKeyAndOrderFront(nil)
        return true
    }

    private func restoreWidgetPosition() {
        guard let widget, let mainWindow else { return }
        let frames = NSScreen.screens.map(\.visibleFrame)
        if let origin = Self.replacementOrigin(for: widget.frame, main: mainWindow.frame, screens: frames) {
            widget.setFrameOrigin(origin)
            saveWidgetOrigin(origin)
        }
    }

    static func replacementOrigin(for panel: CGRect, main: CGRect, screens: [CGRect]) -> CGPoint? {
        guard !screens.contains(where: { $0.intersects(panel) }),
              let screen = screens.first(where: { $0.intersects(main) }) ?? screens.first else { return nil }
        return CGPoint(x: max(screen.minX, min(main.minX, screen.maxX - panel.width)),
                       y: max(screen.minY, min(main.maxY, screen.maxY) - panel.height))
    }

    func toggle() {
        if mode == .widget { showInstrument() } else { showWidget() }
    }

    func showWidget() {
        guard let model, let mainWindow else { return }
        if widget == nil {
            let panel = TempoPanel(
                contentRect: NSRect(x: 0, y: 0, width: DisplayGeometry.widgetWidth, height: DisplayGeometry.widgetHeight),
                styleMask: [.borderless, .miniaturizable], backing: .buffered, defer: false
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
            if let saved = savedWidgetOrigin {
                panel.setFrameOrigin(saved)
            } else {
                let topLeft = NSPoint(x: mainWindow.frame.minX, y: mainWindow.frame.maxY)
                panel.setFrameTopLeftPoint(topLeft)
            }
            if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
            moveObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification, object: panel, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let panel = self.widget else { return }
                    self.saveWidgetOrigin(panel.frame.origin)
                }
            }
        }
        restoreWidgetPosition()
        // Show the replacement before hiding the instrument: never leave no visible window.
        mode = .widget
        if widget?.isMiniaturized == true { widget?.deminiaturize(nil) }
        widget?.makeKeyAndOrderFront(nil)
        mainWindow.orderOut(nil)
    }

    func showInstrument() {
        guard let mainWindow else { return }
        if let widget { saveWidgetOrigin(widget.frame.origin) }
        if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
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
