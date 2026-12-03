import Foundation
import UserNotifications

/// Gentle two-step reminders: a soft heads-up, then a go-now.
/// Worded as actions, not events. Few, dismissable, never guilt.
final class NotificationService: ObservableObject {
    static let shared = NotificationService()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private let center = UNUserNotificationCenter.current()
    let headsUpMinutes = 10

    init() {
        refresh()
    }

    func refresh() {
        center.getNotificationSettings { settings in
            DispatchQueue.main.async { self.authorizationStatus = settings.authorizationStatus }
        }
    }

    func requestAuthorization() async {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        await MainActor.run { self.authorizationStatus = granted ? .authorized : .denied }
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    /// Schedules heads-up + go-now for a timed task. Replaces older reminders for it.
    func scheduleReminders(for task: TaskItem) {
        cancelReminders(for: task)
        // Only when he said a time or asked; never for a guessed time.
        guard isAuthorized, task.remindMe, !task.completed, let start = task.scheduledTime, start > Date() else { return }

        let headsUpAt = start.addingTimeInterval(-TimeInterval(headsUpMinutes * 60))
        if headsUpAt > Date() {
            let content = UNMutableNotificationContent()
            content.title = String(format: Copy.reminderHeadsUpTitle, headsUpMinutes)
            content.body = task.title
            content.interruptionLevel = .passive
            add(id: "headsup-\(task.id.uuidString)", content: content, at: headsUpAt)
        }

        let content = UNMutableNotificationContent()
        content.title = Self.actionPhrase(for: task.title)
        content.body = task.title
        // Quiet: a banner, no sound.
        content.interruptionLevel = .active
        add(id: "gonow-\(task.id.uuidString)", content: content, at: start)
    }

    func cancelReminders(for task: TaskItem) {
        center.removePendingNotificationRequests(withIdentifiers: [
            "headsup-\(task.id.uuidString)",
            "gonow-\(task.id.uuidString)"
        ])
    }

    private func add(id: String, content: UNMutableNotificationContent, at date: Date) {
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        // Optional limits (Settings > Gentle reminders): skip quiet hours and
        // keep to a few a day. Off by default: then every reminder he asked for is added.
        guard let limits = GentleReminderService.currentLimits() else {
            center.add(request)
            return
        }
        let center = self.center
        center.getPendingNotificationRequests { pending in
            let cal = Calendar.current
            let sameDay = pending.filter { req in
                guard req.identifier.hasPrefix("headsup-") || req.identifier.hasPrefix("gonow-"),
                      let t = (req.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() else { return false }
                return cal.isDate(t, inSameDayAs: date)
            }.count
            if limits.allows(at: date, alreadyThatDay: sameDay, calendar: cal) {
                center.add(request)
            }
        }
    }

    /// The action, not the event ("Time to leave", not "Dentist").
    static func actionPhrase(for title: String) -> String {
        let t = title.lowercased()
        if t.contains("leave") || t.contains("go to") || t.contains("head to") { return Copy.reminderLeave }
        if t.contains("call") || t.contains("meeting") || t.contains("meet") || t.contains("class") { return Copy.reminderJoin }
        if t.contains("submit") || t.contains("deadline") || t.contains("send") { return Copy.reminderSubmit }
        if t.contains("pack") || t.contains("prepare") || t.contains("get ready") { return Copy.reminderGetReady }
        return Copy.reminderStart
    }
}
