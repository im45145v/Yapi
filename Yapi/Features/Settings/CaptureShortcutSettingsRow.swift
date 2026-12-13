import SwiftUI
import AppKit

/// Settings > General: the global capture shortcut, with Change and Reset.
struct CaptureShortcutSettingsRow: View {
    @StateObject private var recorder = HotkeyRecorder()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(Copy.settingsCaptureShortcut)
                Spacer()
                if recorder.isRecording {
                    Text(Copy.settingsCaptureShortcutListening)
                        .foregroundStyle(DesignTokens.Colors.accent)
                    Button(Copy.cancel) { recorder.cancel() }
                } else {
                    Text(recorder.current?.display ?? Copy.settingsCaptureShortcutNone)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Button(Copy.settingsCaptureShortcutChange) { recorder.start() }
                    Button(Copy.settingsCaptureShortcutReset) { recorder.reset() }
                        .disabled(recorder.current == HotkeyShortcut.default)
                }
            }
            if recorder.isRecording {
                Text(Copy.settingsCaptureShortcutListeningHelp)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            if let message = recorder.message {
                Text(message)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.warm)
            }
        }
        .onAppear { recorder.refresh() }
        .onDisappear { recorder.cancel() }
    }
}

/// Records the next key press with ⌘, ⌥ or ⌃ through a local key monitor
/// (Yapi's own windows only, so no Accessibility permission). Esc, or
/// switching to another app, cancels. Keys other apps type or edit with
/// (⌘V, ⌥E) are not taken; it keeps listening.
@MainActor
final class HotkeyRecorder: ObservableObject {
    /// The shortcut that works now; nil when none could be registered.
    @Published private(set) var current: HotkeyShortcut?
    @Published private(set) var isRecording = false
    @Published private(set) var message: String?
    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?

    init() {
        current = Self.working
    }

    func refresh() {
        guard !isRecording else { return }
        current = Self.working
    }

    private static var working: HotkeyShortcut? {
        guard let delegate = AppDelegate.shared else { return HotkeyShortcut.current }
        return delegate.workingHotkey
    }

    func start() {
        guard !isRecording else { return }
        message = nil
        isRecording = true
        // While recording, the current shortcut is a plain key press, so it can be picked again.
        AppDelegate.shared?.pauseHotkey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            let consumed: Bool = MainActor.assumeIsolated {
                self?.handle(keyCode: keyCode, flags: flags) ?? false
            }
            return consumed ? nil : event
        }
        // Switching to another app ends recording, so the old shortcut comes back.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
    }

    func cancel() {
        guard isRecording else { return }
        message = nil
        stopMonitor()
        AppDelegate.shared?.resumeHotkey()
    }

    func reset() {
        apply(.default)
    }

    /// True when the key press was used here (and should go no further).
    private func handle(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        guard isRecording else { return false }
        if UInt32(keyCode) == HotkeyShortcut.escapeKeyCode {
            cancel()
            return true
        }
        let shortcut = HotkeyShortcut(keyCode: UInt32(keyCode), modifiers: Self.carbonModifiers(flags))
        // Not a usable shortcut (no ⌘, ⌥ or ⌃): keep listening. The help line says what to hold.
        guard shortcut.isValid else { return true }
        // ⌘V, ⌘Q, ⌥E and the like would be taken from every app: keep listening.
        guard shortcut.isAcceptable else {
            message = Copy.settingsCaptureShortcutTypingKey
            return true
        }
        stopMonitor()
        apply(shortcut)
        return true
    }

    private func apply(_ shortcut: HotkeyShortcut) {
        if let delegate = AppDelegate.shared {
            let changed = delegate.changeHotkey(to: shortcut)
            current = delegate.workingHotkey
            message = changed ? nil : Copy.settingsCaptureShortcutInUse
        } else {
            shortcut.save(to: .standard)
            current = shortcut
            message = nil
        }
    }

    private func stopMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        isRecording = false
    }

    /// NSEvent modifier flags to Carbon's mask (⌘ 0x0100, ⇧ 0x0200, ⌥ 0x0800, ⌃ 0x1000).
    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        let f = flags.intersection(.deviceIndependentFlagsMask)
        return HotkeyShortcut.carbonModifiers(
            command: f.contains(.command),
            option: f.contains(.option),
            control: f.contains(.control),
            shift: f.contains(.shift)
        )
    }
}
