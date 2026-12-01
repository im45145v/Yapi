import SwiftUI
import SwiftData

@main
struct YapiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared
    @StateObject private var companion = CompanionService.shared

    var body: some Scene {
        // Always in the menu bar: the point-of-performance cue.
        MenuBarExtra {
            MenuBarContentView()
                .environmentObject(appState)
                .environmentObject(companion)
                .modelContainer(ModelStore.shared)
        } label: {
            MenuBarLabel()
                .modelContainer(ModelStore.shared)
        }
        .menuBarExtraStyle(.window)

        // The calm main window: Today timeline, Focus, Journal, Patterns.
        Window(Copy.appName, id: "main") {
            MainView()
                .environmentObject(appState)
                .environmentObject(companion)
                .modelContainer(ModelStore.shared)
                .frame(minWidth: 720, minHeight: 560)
        }
        .defaultSize(width: 900, height: 720)
        // yapi:// links are handled by AppDelegate. Without this, SwiftUI
        // opens the main Window for every incoming URL.
        .handlesExternalEvents(matching: Set(["yapi-main-window-never"]))
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                // No keyboardShortcut here: Cmd+Shift+Space is already the global
                // Carbon hotkey, and registering it twice would double-toggle.
                Button(Copy.menuBarQuickCapture) { AppDelegate.shared?.showCapturePanel() }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
                .environmentObject(companion)
                .modelContainer(ModelStore.shared)
        }
    }
}
