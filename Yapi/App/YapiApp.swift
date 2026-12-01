import SwiftUI
import SwiftData

@main
struct YapiApp: App {
    @StateObject private var appState = AppState()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Task.self,
            Folder.self,
            Person.self,
            JournalEntry.self,
            FocusSession.self,
            UsageSample.self
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    var body: some Scene {
        // Menu Bar Extra - always visible in menu bar
        MenuBarExtra {
            MenuBarContentView()
                .environmentObject(appState)
                .modelContainer(sharedModelContainer)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                Text(appState.currentTaskTitle)
                    .font(.system(.caption, design: .rounded))
                    .lineLimit(1)
            }
        }
        .menuBarExtraStyle(.window)
        
        // Settings Window
        Settings {
            SettingsView()
                .environmentObject(appState)
                .modelContainer(sharedModelContainer)
        }
        
        // Main Timeline Window (can be shown/hidden)
        Window("Yapi - Your Calm Task Timeline", id: "main") {
            TimelineView()
                .environmentObject(appState)
                .modelContainer(sharedModelContainer)
                .frame(minWidth: 480, minHeight: 600)
        }
        .defaultSize(width: 600, height: 800)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
