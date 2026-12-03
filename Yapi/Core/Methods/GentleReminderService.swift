import Foundation
import UserNotifications
import SwiftData

/// Gentle, action-worded reminders: opt-in, max a few per day, quiet hours
@MainActor
final class GentleReminderService: ObservableObject {
    static let shared = GentleReminderService()
    
    static let enabledKey = "gentle-reminders-enabled"
    static let maxPerDayKey = "gentle-reminders-max-per-day"
    static let quietStartKey = "gentle-reminders-quiet-start"
    static let quietEndKey = "gentle-reminders-quiet-end"
    
    @Published var isEnabled = false
    @Published var maxPerDay = 3
    @Published var quietStartHour = 22  // 10 PM
    @Published var quietEndHour = 8    // 8 AM
    
    private var dailyCount: [String: Int] = [:]
    
    private init() {
        loadSettings()
    }
    
    func loadSettings() {
        isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        maxPerDay = UserDefaults.standard.integer(forKey: Self.maxPerDayKey)
        if maxPerDay == 0 { maxPerDay = 3 }
        quietStartHour = UserDefaults.standard.integer(forKey: Self.quietStartKey)
        if quietStartHour == 0 { quietStartHour = 22 }
        quietEndHour = UserDefaults.standard.integer(forKey: Self.quietEndKey)
        if quietEndHour == 0 { quietEndHour = 8 }
    }
    
    func saveSettings() {
        UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
        UserDefaults.standard.set(maxPerDay, forKey: Self.maxPerDayKey)
        UserDefaults.standard.set(quietStartHour, forKey: Self.quietStartKey)
        UserDefaults.standard.set(quietEndHour, forKey: Self.quietEndKey)
    }
    
    /// Check if we can send a reminder now
    func canSendReminder(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        
        let dayKey = calendar.startOfDay(for: now).timeIntervalSince1970
        let todayKey = String(Int(dayKey))
        let count = dailyCount[todayKey, default: 0]
        
        if count >= maxPerDay {
            return false
        }
        
        let hour = calendar.component(.hour, from: now)
        if isQuietHour(hour) {
            return false
        }
        
        return true
    }
    
    func isQuietHour(_ hour: Int) -> Bool {
        if quietStartHour < quietEndHour {
            return false
        }
        return hour >= quietStartHour || hour < quietEndHour
    }
    
    /// Record that a reminder was sent
    func recordReminderSent(now: Date = Date(), calendar: Calendar = .current) {
        let dayKey = calendar.startOfDay(for: now).timeIntervalSince1970
        let todayKey = String(Int(dayKey))
        dailyCount[todayKey, default: 0] += 1
        
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let yesterdayKey = String(Int(calendar.startOfDay(for: yesterday).timeIntervalSince1970))
        dailyCount.removeValue(forKey: yesterdayKey)
    }
    
    /// Schedule a gentle reminder for a task
    func scheduleGentleReminder(for task: TaskItem, center: UNUserNotificationCenter = .current()) async {
        guard isEnabled else { return }
        guard let time = task.scheduledTime else { return }
        guard time > Date() else { return }
        
        if !canSendReminder() {
            return
        }
        
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: time),
            repeats: false
        )
        
        let content = UNMutableNotificationContent()
        content.title = actionPhrase(for: task)
        content.body = task.title
        content.sound = nil
        content.interruptionLevel = .passive
        
        let request = UNNotificationRequest(
            identifier: "gentle-task-\(task.id.uuidString)",
            content: content,
            trigger: trigger
        )
        
        try? await center.add(request)
        recordReminderSent()
    }
    
    /// Generate an action-oriented reminder phrase
    private func actionPhrase(for task: TaskItem) -> String {
        let title = task.title.lowercased()
        
        if title.contains("call") || title.contains("phone") {
            return "Time for that call"
        } else if title.contains("email") || title.contains("message") || title.contains("text") {
            return "Time to send that"
        } else if title.contains("meeting") || title.contains("meet") {
            return "Time to join"
        } else if title.contains("review") || title.contains("check") {
            return "Time to look at this"
        } else if title.contains("write") || title.contains("draft") {
            return "Time to work on this"
        } else {
            return "Time to start"
        }
    }
}
