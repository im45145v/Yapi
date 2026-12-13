import SwiftUI
import SwiftData

@main
struct YapiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared
    @StateObject private var companion = CompanionService.shared

    var body: some Scene {
        // Always in the menu bar: the point-of-performance cue. Left out
        // only when the saved tasks could not be opened: then the app shows
        // StoreProblemAlert (AppDelegate) and quits, and no view reads the store.
        MenuBarExtra(isInserted: .constant(ModelStore.container != nil)) {
            StoreGate {
                MenuBarContentView()
                    .environmentObject(appState)
                    .environmentObject(companion)
            }
        } label: {
            StoreGate { MenuBarLabel() }
        }
        .menuBarExtraStyle(.window)

        // The calm main window: Today timeline, Focus, Journal, Patterns.
        Window(Copy.appName, id: "main") {
            StoreGate {
                MainView()
                    .environmentObject(appState)
                    .environmentObject(companion)
            }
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
            StoreGate {
                SettingsView()
                    .environmentObject(appState)
                    .environmentObject(companion)
            }
        }
    }
}
