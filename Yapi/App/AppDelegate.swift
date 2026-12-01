import Cocoa
import SwiftUI
import Carbon

class AppDelegate: NSObject, NSApplicationDelegate {
    private var captureWindow: NSWindow?
    private var eventHandler: EventHandlerRef?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Set activation policy to accessory (no Dock icon by default)
        NSApp.setActivationPolicy(.accessory)
        
        // Register global hotkey (Cmd+Shift+Space)
        registerGlobalHotkey()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        if let eventHandler = eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // When clicking menu bar icon, show main timeline
        if !flag {
            if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        return true
    }
    
    // MARK: - Global Hotkey
    
    private func registerGlobalHotkey() {
        // Register Cmd+Shift+Space as the capture hotkey
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        
        InstallEventHandler(GetApplicationEventTarget(), { (nextHandler, event, userData) -> OSStatus in
            guard let appDelegate = userData?.assumingMemoryBound(to: AppDelegate.self).pointee else {
                return OSStatus(eventNotHandledErr)
            }
            
            DispatchQueue.main.async {
                appDelegate.showCapturePanel()
            }
            
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        
        var hotKeyID = EventHotKeyID(signature: 0x59415049, id: 1) // 'YAPI'
        let modifiers = UInt32(cmdKey | shiftKey)
        let keyCode = UInt32(kVK_Space)
        
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, nil)
    }
    
    func showCapturePanel() {
        // Create or show capture window
        if let existing = captureWindow, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        
        let captureView = CaptureView(onDismiss: { [weak self] in
            self?.captureWindow?.close()
        })
        
        let hostingController = NSHostingController(rootView: captureView)
        
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 280),
            styleMask: [.titled, .closable, .nonactivatingPanel, .hudWindow],
            backing: .buffered,
            defer: false
        )
        
        window.title = "Quick Capture"
        window.contentViewController = hostingController
        window.isFloatingPanel = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.center()
        window.makeKeyAndOrderFront(nil)
        
        // Activate the app to bring panel to front
        NSApp.activate(ignoringOtherApps: true)
        
        captureWindow = window
    }
}
