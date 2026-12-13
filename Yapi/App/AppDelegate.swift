import Cocoa
import SwiftUI
import SwiftData
import Carbon.HIToolbox
import os

/// Public (unredacted) log lines for local debugging: `/usr/bin/log stream --predicate 'subsystem == "com.yapi.Yapi"'`.
let yapiLog = Logger(subsystem: "com.yapi.Yapi", category: "app")

func ylog(_ message: String) {
    yapiLog.notice("\(message, privacy: .public)")
}

/// Lives in the menu bar (no Dock icon). Owns the global hotkey and the
/// floating capture panel, which is plain AppKit so it can appear over any app.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static weak var shared: AppDelegate?

    private var capturePanel: CapturePanel?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var escMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        // The saved tasks could not be opened: say so calmly, offer the file
        // in Finder, and quit when he chooses. Nothing else runs (no hotkey,
        // no menu bar content, no backups or launch-time backfills), and the
        // store is never deleted, moved or replaced.
        if let failure = ModelStore.failure {
            closeUnrequestedMainWindows(reason: "store-unavailable")
            closeUnrequestedMainWindowAtLaunch()
            DispatchQueue.main.async {
                StoreProblemAlert.present(failure)
            }
            return
        }
        NSApp.setActivationPolicy(.accessory)
        ProcessInfo.processInfo.disableAutomaticTermination("Yapi is in the menu bar")

        registerGlobalHotkey()
        watchHotkeyDefaults()
        installEscMonitor()
        watchMenus()
        ylog("Yapi: launched, hotkey ref \(hotKeyRef != nil)")

        let container = ModelStore.shared
        UsageTracker.shared.configure(container: container)
        try? RankingService().autoRestStaleTasks(in: ModelContext(container))
        // Pet: the tally is at least what the tasks show, then nap while he is away.
        CompanionService.syncTallyWithTasks(context: ModelContext(container))
        CompanionService.shared.startNapWatch()
        NotificationService.shared.refresh()
        MainActor.assumeIsolated {
            // A focus session left open by a quit or crash: resume it if it
            // could still be running, close it otherwise. Never opens a window.
            FocusSessions.recoverAtLaunch(context: container.mainContext, appState: AppState.shared, companion: CompanionService.shared)
            HabitReminderScheduler.shared.start()
            // Optional app cues for When / I'll plans (off by default).
            CueWatcher.shared.syncWithSetting()
            // Optional daily backup to a folder he picked (off by default).
            BackupService.autoExportIfDue(context: container.mainContext)
            // Optional Composio Google Calendar (off by default): check the connection.
            if ComposioCalendarService.shared.isEnabled { Task { await ComposioCalendarService.shared.refresh() } }
        }
        backupTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { BackupService.autoExportIfDue(context: ModelStore.shared.mainContext) }
        }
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

    /// A chip menu (folder / time) is an NSMenu: while it is open the bar is
    /// still in use, so click-away must not close it.
    private func watchMenus() {
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            CaptureBarState.menuOpen = true
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            // Let the menu's own action run and focus come back first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                CaptureBarState.menuOpen = false
                if let panel = self?.capturePanel, panel.isVisible, !panel.isKeyWindow {
                    panel.makeKey()
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Quitting from the store message: nothing was started, and the last
        // real quit time for focus recovery stays as it was.
        guard ModelStore.container != nil else { return }
        // A focus session still open now stopped at the quit, not at the next
        // launch: recovery credits it only up to here (see FocusSessions).
        UserDefaults.standard.set(Date(), forKey: FocusSessions.quitAtKey)
        UsageTracker.shared.flush()
        unregisterHotkey()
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
            closeIfUnrequestedMain(window)
        }
    }

    private func closeIfUnrequestedMain(_ window: NSWindow) {
        guard !mainWindowRequested, window.isVisible, Self.isMainWindow(window) else { return }
        ylog("Yapi: closing unrequested window id=\(window.identifier?.rawValue ?? "nil") title=\(window.title) size=\(window.frame.size)")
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

    // MARK: - Global hotkey (Cmd+Shift+Space unless changed in Settings)

    /// The shortcut that is registered now (or was, while Settings records a
    /// new one). When none could be registered, the one to try again.
    private(set) var currentHotkey = HotkeyShortcut.default
    /// False when no capture shortcut could be registered (the saved one and
    /// the default both taken at launch, or a re-register failed).
    private(set) var hotkeyRegistered = true

    /// The shortcut that works now, for the menu and Settings; nil when none does.
    var workingHotkey: HotkeyShortcut? { hotkeyRegistered ? currentHotkey : nil }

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

        let saved = HotkeyShortcut.load(from: .standard)
        // A saved key other apps type with (⌘V, ⌥E) is never registered. If
        // the saved one can't be had right now, the default still may.
        if let working = HotkeyShortcut.pickAtLaunch(saved: saved, register: { self.registerHotkey($0) == noErr }) {
            currentHotkey = working
            hotkeyRegistered = true
        } else {
            // Nothing works: the menu shows no shortcut. Resume tries this again.
            currentHotkey = saved.isAcceptable ? saved : .default
            hotkeyRegistered = false
        }
        // The menu shows what is registered, which after a fallback is not
        // what is saved, and nothing when none is.
        NotificationCenter.default.post(name: .yapiHotkeyChanged, object: nil)
    }

    /// The stored shortcut as last seen, so only a real change is acted on.
    private var lastStoredHotkey = HotkeyShortcut.default

    /// Settings calls changeHotkey directly. This also catches the stored
    /// pair changing some other way (a backup restored with Replace).
    private func watchHotkeyDefaults() {
        lastStoredHotkey = HotkeyShortcut.load(from: .standard)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.storedHotkeyMaybeChanged()
        }
    }

    private func storedHotkeyMaybeChanged() {
        let stored = HotkeyShortcut.load(from: .standard)
        guard stored != lastStoredHotkey else { return }
        lastStoredHotkey = stored
        guard stored != currentHotkey else { return }
        if !changeHotkey(to: stored) {
            ylog("Yapi: stored hotkey \(stored.display) not available, kept \(currentHotkey.display)")
        }
    }

    /// Registers one shortcut. Only replaces hotKeyRef when it worked.
    @discardableResult
    private func registerHotkey(_ shortcut: HotkeyShortcut) -> OSStatus {
        let hotKeyID = EventHotKeyID(signature: OSType(0x5941_5049), id: 1) // 'YAPI'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        ylog("Yapi: RegisterEventHotKey \(shortcut.display) status \(status) (0 is ok)")
        if status == noErr, let ref {
            hotKeyRef = ref
            return noErr
        }
        return status == noErr ? OSStatus(eventNotHandledErr) : status
    }

    private func unregisterHotkey() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    /// Settings is recording a new shortcut: let the current one through as a
    /// plain key press, so it can be picked again.
    func pauseHotkey() {
        unregisterHotkey()
    }

    /// Recording ended without a change.
    func resumeHotkey() {
        guard hotKeyRef == nil else { return }
        setHotkeyRegistered(registerHotkey(currentHotkey) == noErr)
    }

    private func setHotkeyRegistered(_ registered: Bool) {
        guard registered != hotkeyRegistered else { return }
        hotkeyRegistered = registered
        NotificationCenter.default.post(name: .yapiHotkeyChanged, object: nil)
    }

    /// Swaps the capture shortcut. If the new one can't be registered (taken,
    /// or not allowed), the old one goes back and nothing is saved.
    func changeHotkey(to shortcut: HotkeyShortcut) -> Bool {
        guard shortcut.isAcceptable else {
            resumeHotkey()
            return false
        }
        let old = currentHotkey
        unregisterHotkey()
        if registerHotkey(shortcut) == noErr {
            currentHotkey = shortcut
            hotkeyRegistered = true
            shortcut.save(to: .standard)
            NotificationCenter.default.post(name: .yapiHotkeyChanged, object: nil)
            return true
        }
        setHotkeyRegistered(registerHotkey(old) == noErr)
        return false
    }

    // MARK: - Capture panel

    /// The capture shortcut (⌘⇧Space unless changed in Settings): opens the
    /// bar (listening, by default). Pressed again while it's open, it cancels:
    /// closing tears the view down, which stops the mic and drops anything
    /// not yet saved.
    func toggleCapturePanel() {
        guard ModelStore.container != nil else { return }
        ylog("Yapi: hotkey, panel visible=\(capturePanel?.isVisible == true)")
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

    static func query(_ url: URL, _ name: String) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    #if DEBUG
    /// Removes the newest capture and the tasks (and new people) it made.
    /// Used to clean up after a test capture without touching anything older.
    @MainActor
    private func debugDeleteLastCapture() {
        let context = ModelStore.shared.mainContext
        var descriptor = FetchDescriptor<CaptureRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1
        guard let record = try? context.fetch(descriptor).first else { return }
        var raws = Set<String>()
        for id in record.taskIDs {
            let td = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
            if let task = try? context.fetch(td).first {
                raws.insert(task.rawInput)
                NotificationService.shared.cancelReminders(for: task)
                context.delete(task)
            }
            let hd = FetchDescriptor<Habit>(predicate: #Predicate { $0.id == id })
            if let habit = try? context.fetch(hd).first {
                raws.insert(habit.rawInput)
                context.delete(habit)
            }
        }
        context.delete(record)
        try? context.save()
        let people = (try? context.fetch(FetchDescriptor<Person>())) ?? []
        for person in people where person.tasks.isEmpty && raws.contains(person.extractedFrom) {
            context.delete(person)
        }
        try? context.save()
        HabitReminderScheduler.shared.refresh()
        ylog("debug: deleted last capture (\(raws.count) items)")
    }

    private enum DebugPreview { case menuBar, settings }
    private var debugPreviewWindow: NSWindow?

    /// Debug builds only: shows the menu bar popover's content (or Settings)
    /// in an ordinary window, so it can be screenshotted without clicking the
    /// status item. Closed with yapi://debug-close-preview.
    private func debugShowPreview(_ kind: DebugPreview) {
        debugPreviewWindow?.close()
        let appState = AppState.shared
        let companion = CompanionService.shared
        let window: NSWindow
        switch kind {
        case .menuBar:
            let root = MenuBarContentView()
                .environmentObject(appState)
                .environmentObject(companion)
                .modelContainer(ModelStore.shared)
            let hosting = NSHostingView(rootView: root)
            let size = hosting.fittingSize
            let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = "Yapi menu preview"
            panel.contentView = hosting
            window = panel
        case .settings:
            let root = SettingsView()
                .environmentObject(appState)
                .environmentObject(companion)
                .modelContainer(ModelStore.shared)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
            w.title = "Yapi settings preview"
            w.contentView = NSHostingView(rootView: root)
            window = w
        }
        window.isReleasedWhenClosed = false
        window.center()
        window.orderFrontRegardless()
        debugPreviewWindow = window
        ylog("debug preview \(kind) size=\(window.frame.size)")
    }

    static let debugTestMarker = "yapi-debug-test"

    /// Preview panel for one methods sheet. Uses the named task, else his
    /// most recently touched open task. Pomodoro shows its running state
    /// without starting or saving a session.
    @MainActor
    private func debugShowMethod(_ name: String, title: String?) {
        debugPreviewWindow?.close()
        let context = ModelStore.shared.mainContext
        let open = (try? context.fetch(FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed },
            sortBy: [SortDescriptor(\.lastTouchedAt, order: .reverse)]))) ?? []
        let task = open.first { $0.title == title } ?? open.first
        let content: AnyView
        switch name {
        case "weekly": content = AnyView(WeeklyReviewView())
        case "pomodoro-running": content = AnyView(PomodoroView(task: task, previewRunning: true))
        case "reminders-on":
            // Shown on in memory only; nothing is saved, and closing the
            // preview reloads the real (off) setting.
            GentleReminderService.shared.isEnabled = true
            content = AnyView(Form { GentleRemindersSettingsSection() }.formStyle(.grouped).frame(width: 520, height: 300))
        case "reminders":
            content = AnyView(Form { GentleRemindersSettingsSection() }.formStyle(.grouped).frame(width: 520, height: 300))
        default:
            guard let task else { return }
            let which = TaskMethodSheet(rawValue: name) ?? .intention
            content = AnyView(TaskMethodSheetView(which: which, task: task))
        }
        let root = content
            .environmentObject(AppState.shared)
            .environmentObject(CompanionService.shared)
            .modelContainer(ModelStore.shared)
            .background(.ultraThickMaterial)
        let hosting = NSHostingView(rootView: root)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: hosting.fittingSize), styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Yapi method preview"
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        panel.center()
        panel.orderFrontRegardless()
        debugPreviewWindow = panel
        ylog("debug method \(name) size=\(panel.frame.size)")
    }

    /// Renders just the Mac Calendar settings section (the part of Settings
    /// that sits below the fold) to a PNG in the app's temp folder.
    private func debugRenderSettings() {
        let root = Form { MacCalendarSettingsSection() }
            .formStyle(.grouped)
            .environmentObject(AppState.shared)
            .modelContainer(ModelStore.shared)
            .frame(width: 560, height: 260)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: 560, height: 260)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            hosting.layoutSubtreeIfNeeded()
            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("yapi-settings-calendar.png")
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: url)
                ylog("debug settings render \(url.path) bytes=\(data.count)")
            }
            _ = window
        }
    }

    /// Renders one Settings section to a PNG in the app's temp folder.
    private func debugRenderSection(_ name: String) {
        let root: AnyView
        let height: CGFloat
        switch name {
        case "backup":
            root = AnyView(Form { BackupSettingsSection() }.formStyle(.grouped))
            height = 300
        default:
            root = AnyView(Form { ComposioSettingsSection() }.formStyle(.grouped))
            height = 420
        }
        let view = root
            .environmentObject(AppState.shared)
            .modelContainer(ModelStore.shared)
            .frame(width: 560, height: height)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 560, height: height)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            hosting.layoutSubtreeIfNeeded()
            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("yapi-section-\(name.isEmpty ? "composio" : name).png")
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: url)
                ylog("debug section render \(url.lastPathComponent) bytes=\(data.count)")
            }
            _ = window
        }
    }

    /// Shows the event confirmation card for some text in a preview panel.
    /// Nothing is sent: the Add button needs a real connection and a click.
    private func debugShowEventCard(_ text: String) {
        debugPreviewWindow?.close()
        let body = EventProposalParser.explicitIntent(text) ?? text
        guard let proposal = EventProposalParser.parse(body) else { return }
        let root = EventConfirmCard(proposal: proposal, onSaveAsTask: {}, onCancel: {})
            .padding(12)
            .frame(width: CaptureView.width)
            .background(.ultraThickMaterial)
        let hosting = NSHostingView(rootView: root)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: hosting.fittingSize), styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Yapi event card preview"
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        panel.center()
        panel.orderFrontRegardless()
        debugPreviewWindow = panel
        ylog("debug event card title=\(proposal.title) minutes=\(proposal.durationMinutes) timeStated=\(proposal.timeWasStated)")
    }

    private func debugPost(text: String) {
        for scalar in text.unicodeScalars {
            debugPostKey(characters: String(scalar), keyCode: 0)
        }
    }

    private func debugPostKey(characters: String, keyCode: UInt16) {
        guard let panel = capturePanel, panel.isVisible else { ylog("debug key: no panel"); return }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            ) {
                NSApp.postEvent(event, atStart: false)
            }
        }
    }
    #endif

    func showCapturePanel(listening: Bool, initialText: String = "") {
        guard ModelStore.container != nil else { return }
        let panel = capturePanel ?? makeCapturePanel()
        capturePanel = panel

        // Fresh view each time, so the bar always opens empty and calm.
        let root = CaptureView(
            startListening: listening,
            initialText: initialText,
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
        focus(panel)
        closeUnrequestedMainWindows(reason: "capture")
        DispatchQueue.main.async { [weak self] in
            self?.closeUnrequestedMainWindows(reason: "capture+async")
        }
    }

    /// The bar must really be the key window, or typing and Esc go to the
    /// app underneath. Activate Yapi (it has no Dock icon, so nothing else
    /// appears), make the panel key, then hand focus to its text field.
    private func focus(_ panel: CapturePanel) {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        panel.makeKeyAndOrderFront(nil)
        // Activation can land late (another app finishing a click, a URL
        // open from Terminal). Retry a few times until the bar is key.
        for delay in [0.0, 0.08, 0.25, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard panel.isVisible, !panel.isKeyWindow else { return }
                NSApp.activate(ignoringOtherApps: true)
                panel.orderFrontRegardless()
                panel.makeKey()
                ylog("Yapi: capture panel focus retry +\(delay)s key=\(panel.isKeyWindow) appActive=\(NSApp.isActive)")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            ylog("Yapi: capture panel key=\(panel.isKeyWindow) appActive=\(NSApp.isActive) frame=\(panel.frame)")
        }
    }

    /// Esc always reaches the bar, whatever has focus inside it. The bar
    /// decides: close the spelling row if open, otherwise close (cancelling
    /// anything unsaved).
    private func installEscMonitor() {
        guard escMonitor == nil else { return }
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == UInt16(kVK_Escape),
                  let panel = self?.capturePanel, panel.isVisible,
                  event.window === panel || NSApp.keyWindow === panel else { return event }
            ylog("Yapi: Esc in capture panel")
            NotificationCenter.default.post(name: .yapiCaptureEscape, object: nil)
            return nil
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
        panel.becomesKeyOnlyIfNeeded = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        // Easy to leave: clicking anywhere else closes the bar (no question).
        // A short grace period ignores focus blips, and a system permission
        // prompt (CaptureBarState.holdOpen) doesn't count as leaving.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak panel] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                guard let panel, panel.isVisible, !panel.isKeyWindow, !CaptureBarState.holdOpen,
                      !CaptureBarState.menuOpen else { return }
                // A menu from a chip is tracking: the bar is still in use.
                if panel.attachedSheet != nil { return }
                ylog("Yapi: capture panel lost focus, closing")
                panel.close()
            }
        }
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

    private var backupTimer: Timer?

    /// Opens Yapi's Settings window (only when he asked, e.g. "Connect in Settings").
    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    func openMainWindow(section: MainSection? = nil) {
        guard ModelStore.container != nil else { return }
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
        // A yapi:// link while the store could not be opened does nothing:
        // the store message is already showing.
        guard ModelStore.container != nil else { return }
        for url in urls {
            guard url.scheme?.lowercased() == "yapi" else { continue }
            let host = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
            ylog("Yapi: open url \(url.absoluteString) host \(host)")
            // Only "open"-style links show the main window. Capture links never do.
            switch host {
            case "capture", "quick-capture":
                showCapturePanel()
            case "listen", "speak":
                showCapturePanel(listening: true)
            case "type":
                // yapi://type?text=… opens the bar with that text (handy for Shortcuts).
                showCapturePanel(listening: false, initialText: Self.query(url, "text") ?? "")
            case "open", "main", "timeline", "today":
                openMainWindow(section: .today)
            case "focus":
                openMainWindow(section: .focus)
            case "journal":
                openMainWindow(section: .journal)
            case "patterns":
                openMainWindow(section: .patterns)
            case "calendar":
                openMainWindow(section: .calendar)
            case "list", "tasks":
                openMainWindow(section: .list)
            case "habits":
                openMainWindow(section: .habits)
            case "weekly-review", "week":
                openMainWindow(section: .patterns)
                AppState.shared.showingWeeklyReview = true
            #if DEBUG
            // Debug builds only: feed keys to the bar in-process, so typing and
            // Esc can be checked without Accessibility permission for a tool.
            case "debug-type":
                debugPost(text: Self.query(url, "text") ?? "")
            case "debug-return":
                debugPostKey(characters: "\r", keyCode: UInt16(kVK_Return))
            case "debug-esc":
                debugPostKey(characters: "\u{1b}", keyCode: UInt16(kVK_Escape))
            case "debug-delete-last-capture":
                MainActor.assumeIsolated { debugDeleteLastCapture() }
            case "debug-undo":
                NotificationCenter.default.post(name: .yapiCaptureDebugUndo, object: nil)
            case "debug-menubar":
                debugShowPreview(.menuBar)
            case "debug-settings":
                debugShowPreview(.settings)
            case "debug-render-settings":
                debugRenderSettings()
            case "debug-render-section":
                let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "name" }?.value ?? ""
                debugRenderSection(name)
            case "debug-backup-check":
                // Writes a backup of the real store to the app's temp folder,
                // reads it back and logs the merge preview. Changes nothing.
                MainActor.assumeIsolated {
                    let context = ModelStore.shared.mainContext
                    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(YapiBackup.fileName())
                    do {
                        try BackupService.write(try BackupService.makeBackup(context: context), to: url)
                        let p = try BackupService.preview(url: url, context: context)
                        ylog("debug backup counts=\(p.backup.counts) plan=\(p.plan) file=\(url.lastPathComponent)")
                    } catch {
                        ylog("debug backup failed \(error)")
                    }
                }
            case "debug-event-card":
                let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value ?? ""
                debugShowEventCard(text)
            case "debug-close-preview":
                debugPreviewWindow?.close()
                debugPreviewWindow = nil
                MainActor.assumeIsolated { GentleReminderService.shared.loadSettings() }
            case "debug-method":
                // Shows one methods sheet for a task in a preview panel. Nothing
                // is saved unless a button in it is clicked.
                let name = Self.query(url, "name") ?? "intention"
                MainActor.assumeIsolated { debugShowMethod(name, title: Self.query(url, "task")) }
            case "debug-test-task":
                // A clearly named test task with a When / I'll plan and a guess.
                MainActor.assumeIsolated {
                    let context = ModelStore.shared.mainContext
                    let task = TaskItem(title: "Yapi test: draft the intro", rawInput: Self.debugTestMarker, scheduledDate: Calendar.current.startOfDay(for: Date()))
                    task.implementationIntention = MethodsLogic.intentionText(when: "I sit down after lunch", then: "open the doc and write one line")
                    task.estimatedMinutes = 20
                    task.estimateRecordedAt = Date()
                    context.insert(task)
                    try? context.save()
                    ylog("debug test task added")
                }
            case "debug-delete-test-tasks":
                MainActor.assumeIsolated {
                    let context = ModelStore.shared.mainContext
                    let marker = Self.debugTestMarker
                    let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.rawInput == marker }))) ?? []
                    for t in tasks { context.delete(t) }
                    try? context.save()
                    ylog("debug test tasks deleted \(tasks.count)")
                }
            case "debug-close-main":
                for w in NSApp.windows where Self.isMainWindow(w) { w.close() }
            case "debug-state":
                ylog("debug-state panelVisible=\(capturePanel?.isVisible == true) key=\(capturePanel?.isKeyWindow == true) active=\(NSApp.isActive) frame=\(capturePanel?.frame ?? .zero) firstResponder=\(String(describing: capturePanel?.firstResponder.map { type(of: $0) }))")
            #endif
            default:
                break
            }
        }
    }
}

extension Notification.Name {
    static let yapiOpenMain = Notification.Name("yapi.openMain")
    static let yapiCaptureEscape = Notification.Name("yapi.captureEscape")
    static let yapiCaptureDebugUndo = Notification.Name("yapi.captureDebugUndo")
    static let yapiHotkeyChanged = Notification.Name("yapi.hotkeyChanged")
    /// Posted just before every focus and flexible timer session is deleted
    /// (Delete all, Replace import). Views that hold one let go of it.
    static let yapiSessionsWillBeDeleted = Notification.Name("yapi.sessionsWillBeDeleted")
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
