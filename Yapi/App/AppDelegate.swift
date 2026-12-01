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
        ProcessInfo.processInfo.disableAutomaticTermination("Yapi is in the menu bar")

        registerGlobalHotkey()
        NSLog("Yapi: launched, hotkey ref \(hotKeyRef != nil)")

        let container = ModelStore.shared
        UsageTracker.shared.configure(container: container)
        try? RankingService().autoRestStaleTasks(in: ModelContext(container))
        NotificationService.shared.refresh()
        let names = [
            NSWindow.didBecomeMainNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSApplication.didBecomeActiveNotification
        ]
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                self?.closeUnrequestedMainWindows(reason: note.name.rawValue)
            }
        }
        closeUnrequestedMainWindowAtLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        UsageTracker.shared.flush()
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
    }

    /// Reopen (Finder/Spotlight launch, `open yapi://…` on a running app) must
    /// never pop the big window. The menu bar icon is the way in.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        false
    }

    /// SwiftUI may create or restore the main Window at launch on its own.
    /// Close it unless someone explicitly asked for it.
    private func closeUnrequestedMainWindowAtLaunch() {
        for delay in [0.2, 0.8, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.mainWindowRequested else { return }
                self.closeUnrequestedMainWindows(reason: "launch+\(delay)")
            }
        }
    }

    func closeUnrequestedMainWindows(reason: String) {
        guard !mainWindowRequested else { return }
        for window in NSApp.windows {
            let size = window.frame.size
            NSLog("Yapi: window scan [\(reason)] class=\(type(of: window)) id=\(window.identifier?.rawValue ?? "nil") title=\(window.title.debugDescription) size=\(size) level=\(window.level.rawValue) visible=\(window.isVisible) panel=\(window is NSPanel)")
            closeIfUnrequestedMain(window)
        }
    }

    private func closeIfUnrequestedMain(_ window: NSWindow) {
        guard !mainWindowRequested, window.isVisible, Self.isMainWindow(window) else { return }
        NSLog("Yapi: closing unrequested window id=\(window.identifier?.rawValue ?? "nil") title=\(window.title) size=\(window.frame.size)")
        window.isRestorable = false
        window.orderOut(nil)
        window.close()
    }

    static func isMainWindow(_ window: NSWindow) -> Bool {
        guard !(window is NSPanel) else { return false }
        let id = window.identifier?.rawValue ?? ""
        if id.localizedCaseInsensitiveContains("main") { return true }
        if window.title == Copy.appName { return true }
        // Hidden title bar can leave title empty and the SwiftUI id unset
        // for a moment. The Today window is the large normal-level window.
        let size = window.frame.size
        // Don't close the menu bar extra (narrow) or the capture panel (already excluded).
        if size.width >= 700 && size.height >= 540 {
            return true
        }
        return false
    }

    /// Set by every explicit "open the window" action.
    private(set) var mainWindowRequested = false
    func noteMainWindowRequested() { mainWindowRequested = true }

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
        let status = RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | shiftKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        NSLog("Yapi: RegisterEventHotKey status \(status) (0 is ok)")
    }

    // MARK: - Capture panel

    /// ⌘⇧Space: opens the bar (listening, by default). Pressed again while
    /// it's open, it cancels: closing tears the view down, which stops the mic
    /// and drops anything not yet saved.
    func toggleCapturePanel() {
        if let panel = capturePanel, panel.isVisible {
            panel.close()
        } else {
            showCapturePanel()
        }
    }

    static let listenOnHotkeyKey = "yapi.capture.listenOnHotkey"

    /// Hands-free is the default; Settings can turn it off.
    static var listenOnHotkey: Bool {
        UserDefaults.standard.object(forKey: listenOnHotkeyKey) as? Bool ?? true
    }

    @objc func showCapturePanel() {
        showCapturePanel(listening: Self.listenOnHotkey)
    }

    func showCapturePanel(listening: Bool) {
        let panel = capturePanel ?? makeCapturePanel()
        capturePanel = panel

        // Fresh view each time, so the bar always opens empty and calm.
        let root = CaptureView(
            startListening: listening,
            onDismiss: { [weak panel] in panel?.close() },
            onSize: { [weak panel] size in panel?.fit(contentSize: size) }
        )
        .modelContainer(ModelStore.shared)
        let hosting = NSHostingView(rootView: root)
        // We size the panel ourselves from the SwiftUI layout (onSize), so the
        // bar grows by a chip row only when there is something to show.
        hosting.sizingOptions = []
        panel.contentView = hosting
        let fitting = hosting.fittingSize
        panel.setContentSize(fitting.width > 0 ? fitting : NSSize(width: CaptureView.width, height: 48))

        positionPanel(panel)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        closeUnrequestedMainWindows(reason: "capture")
        DispatchQueue.main.async { [weak self] in
            self?.closeUnrequestedMainWindows(reason: "capture+async")
        }
    }

    private func makeCapturePanel() -> CapturePanel {
        let panel = CapturePanel(
            contentRect: NSRect(x: 0, y: 0, width: CaptureView.width, height: 48),
            // Borderless: no title bar, so the window is exactly the bar.
            styleMask: [.borderless, .nonactivatingPanel],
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
        // Top edge at ~72% of the screen height; growth goes downward (see CapturePanel).
        let top = frame.minY + frame.height * 0.72
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: top - size.height))
    }

    // MARK: - Main window

    func openMainWindow(section: MainSection? = nil) {
        mainWindowRequested = true
        if let section { AppState.shared.selectedSection = section }
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { Self.isMainWindow($0) }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        // The SwiftUI Window scene is not created until something calls openWindow.
        NotificationCenter.default.post(name: .yapiOpenMain, object: section)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard url.scheme?.lowercased() == "yapi" else { continue }
            let host = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
            NSLog("Yapi: open url \(url.absoluteString) host \(host)")
            // Only "open"-style links show the main window. Capture links never do.
            switch host {
            case "capture", "quick-capture":
                showCapturePanel()
            case "listen", "speak":
                showCapturePanel(listening: true)
            case "type":
                showCapturePanel(listening: false)
            case "open", "main", "timeline", "today":
                openMainWindow(section: .today)
            case "focus":
                openMainWindow(section: .focus)
            case "journal":
                openMainWindow(section: .journal)
            case "patterns":
                openMainWindow(section: .patterns)
            default:
                break
            }
        }
    }
}

extension Notification.Name {
    static let yapiOpenMain = Notification.Name("yapi.openMain")
}

/// A floating panel that can take keyboard focus and closes on Esc.
final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    /// Dropping the content view on close runs the SwiftUI onDisappear, which
    /// stops the microphone and cancels any unsaved capture.
    override func close() {
        super.close()
        // Next run loop turn: never pull the view out from under its own button action.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isVisible else { return }
            self.contentView = nil
        }
    }

    /// Follows the SwiftUI size, keeping the top edge still, so a chip row
    /// appearing extends the bar downward like Spotlight.
    func fit(contentSize size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        // Outside SwiftUI's layout pass.
        DispatchQueue.main.async { [weak self] in self?.applyFit(size) }
    }

    private func applyFit(_ size: CGSize) {
        let target = size // borderless: frame == content
        guard abs(target.height - frame.height) > 0.5 || abs(target.width - frame.width) > 0.5 else { return }
        let top = frame.maxY
        setFrame(NSRect(x: frame.minX, y: top - target.height, width: target.width, height: target.height), display: true)
    }
}
