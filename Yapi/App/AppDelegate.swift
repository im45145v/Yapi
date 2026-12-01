import Cocoa
import SwiftUI
import SwiftData
import Carbon.HIToolbox

/// Lives in the menu bar (no Dock icon). Owns the global hotkey and the
/// floating capture panel, which is plain AppKit so it can appear over any app.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static weak var shared: AppDelegate?

    private var capturePanel: CapturePanel?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        NSApp.setActivationPolicy(.accessory)

        registerGlobalHotkey()

        let container = ModelStore.shared
        UsageTracker.shared.configure(container: container)
        try? RankingService().autoRestStaleTasks(in: ModelContext(container))
        NotificationService.shared.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        UsageTracker.shared.flush()
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openMainWindow() }
        return true
    }

    // MARK: - Global hotkey (Cmd+Shift+Space)

    /// Carbon hotkeys need no Accessibility permission and work in the sandbox.
    private func registerGlobalHotkey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData -> OSStatus in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { delegate.toggleCapturePanel() }
            return noErr
        }, 1, &eventType, selfPointer, &hotKeyHandler)

        let hotKeyID = EventHotKeyID(signature: OSType(0x5941_5049), id: 1) // 'YAPI'
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | shiftKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: - Capture panel

    func toggleCapturePanel() {
        if let panel = capturePanel, panel.isVisible {
            panel.close()
        } else {
            showCapturePanel()
        }
    }

    @objc func showCapturePanel() {
        let panel = capturePanel ?? makeCapturePanel()
        capturePanel = panel

        // Fresh view each time, so the panel always opens empty and calm.
        let root = CaptureView(onDismiss: { [weak panel] in panel?.close() })
            .modelContainer(ModelStore.shared)
        let hosting = NSHostingView(rootView: root)
        hosting.translatesAutoresizingMaskIntoConstraints = true
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize.width > 0 ? hosting.fittingSize : NSSize(width: 560, height: 260))

        positionPanel(panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func makeCapturePanel() -> CapturePanel {
        let panel = CapturePanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 260),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        return panel
    }

    /// Upper third of the screen with the mouse, like Spotlight.
    private func positionPanel(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.minY + frame.height * 0.68 - size.height / 2)
        panel.setFrameOrigin(origin)
    }

    // MARK: - Main window

    func openMainWindow(section: MainSection? = nil) {
        if let section { AppState.shared.selectedSection = section }
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }) {
            window.makeKeyAndOrderFront(nil)
        }
    }
}

/// A floating panel that can take keyboard focus and closes on Esc.
final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        close()
    }
}
