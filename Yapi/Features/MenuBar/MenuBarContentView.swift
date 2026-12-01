import SwiftUI
import SwiftData

// Feature 2: Menu bar background app
// Shows now/next task, quick capture button
struct MenuBarContentView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @Environment(\.openWindow) private var openWindow
    
    @Query(filter: #Predicate<Task> { !$0.completed && !$0.isResting && $0.scheduledTime != nil },
           sort: \Task.scheduledTime)
    private var upcomingTasks: [Task]
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            // Current/Next task
            if let nextTask = upcomingTasks.first(where: { ($0.scheduledTime ?? Date()) > Date() }) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Copy.menuBarNext.replacingOccurrences(of: "%@", with: nextTask.title))
                        .font(DesignTokens.Typography.bodyBold)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    if let scheduledTime = nextTask.scheduledTime {
                        Text(timeUntil(scheduledTime))
                            .font(DesignTokens.Typography.caption)
                            .foregroundColor(DesignTokens.Colors.textSecondary)
                    }
                }
                .padding(.bottom, DesignTokens.Spacing.sm)
            } else {
                Text(Copy.menuBarNoTasks)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .padding(.bottom, DesignTokens.Spacing.sm)
            }
            
            Divider()
            
            // Quick actions
            Button(Copy.menuBarQuickCapture) {
                NSApp.sendAction(#selector(AppDelegate.showCapturePanel), to: nil, from: nil)
            }
            
            Button(Copy.menuBarOpenTimeline) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            
            Divider()
            
            Button(Copy.menuBarSettings) {
                NSApp.sendAction(#selector(NSApplication.showSettingsWindow(_:)), to: nil, from: nil)
            }
            
            Button(Copy.menuBarQuit) {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(DesignTokens.Spacing.md)
        .frame(width: 280)
    }
    
    private func timeUntil(_ date: Date) -> String {
        let interval = date.timeIntervalSinceNow
        let minutes = Int(interval / 60)
        
        if minutes < 1 {
            return "Now"
        } else if minutes < 60 {
            return "in \(minutes)m"
        } else {
            let hours = minutes / 60
            return "in \(hours)h \(minutes % 60)m"
        }
    }
}
