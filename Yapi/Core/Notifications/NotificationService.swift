import Foundation
import UserNotifications

// Gentle two-step reminders (heads-up, then go-now)
// Worded as actions, not events
// Few and dismissable, snooze never means guilt

class NotificationService: ObservableObject {
    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    
    private let center = UNUserNotificationCenter.current()
    
    init() {
        Task {
            await checkAuthorization()
        }
    }
    
    @MainActor
    func checkAuthorization() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }
    
    func requestAuthorization() async throws {
        let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        await MainActor.run {
            authorizationStatus = granted ? .authorized : .denied
        }
    }
    
    // Schedule two-step reminder for a task
    func scheduleReminder(for task: Task, headsUpMinutes: Int = 10) {
        guard let scheduledTime = task.scheduledTime else { return }
        
        // Calculate times
        let headsUpTime = scheduledTime.addingTimeInterval(-TimeInterval(headsUpMinutes * 60))
        let goNowTime = scheduledTime
        
        // Heads-up notification (soft)
        let headsUpContent = UNMutableNotificationContent()
        headsUpContent.title = "Coming up soon"
        headsUpContent.body = task.title
        headsUpContent.sound = .default
        headsUpContent.interruptionLevel = .passive
        
        let headsUpTrigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: headsUpTime),
            repeats: false
        )
        
        let headsUpRequest = UNNotificationRequest(
            identifier: "headsup-\(task.id.uuidString)",
            content: headsUpContent,
            trigger: headsUpTrigger
        )
        
        // Go-now notification (action-oriented)
        let goNowContent = UNMutableNotificationContent()
        goNowContent.title = actionPhrase(for: task)
        goNowContent.body = task.title
        goNowContent.sound = .defaultCritical
        goNowContent.interruptionLevel = .timeSensitive
        
        let goNowTrigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: goNowTime),
            repeats: false
        )
        
        let goNowRequest = UNNotificationRequest(
            identifier: "gonow-\(task.id.uuidString)",
            content: goNowContent,
            trigger: goNowTrigger
        )
        
        // Schedule both
        center.add(headsUpRequest)
        center.add(goNowRequest)
    }
    
    // Cancel reminders for a task
    func cancelReminders(for task: Task) {
        let identifiers = [
            "headsup-\(task.id.uuidString)",
            "gonow-\(task.id.uuidString)"
        ]
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
    
    // Generate action phrase (not just the event)
    private func actionPhrase(for task: Task) -> String {
        let title = task.title.lowercased()
        
        // Check for common patterns
        if title.contains("leave") || title.contains("go to") {
            return "Time to leave"
        } else if title.contains("call") || title.contains("meeting") {
            return "Join now"
        } else if title.contains("submit") || title.contains("deadline") {
            return "Submit now"
        } else if title.contains("pack") || title.contains("prepare") {
            return "Get ready"
        }
        
        // Default
        return "Time to start"
    }
}
