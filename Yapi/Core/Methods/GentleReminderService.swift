import Foundation
import SwiftUI

/// Optional limits for Yapi's reminders: at most a few a day and quiet hours.
/// Off by default. Reminders themselves stay opt-in per task ("remind me")
/// and still need macOS notification permission (Settings > Reminders).
/// NotificationService asks this before adding any reminder.
@MainActor
final class GentleReminderService: ObservableObject {
    static let shared = GentleReminderService()

    nonisolated static let enabledKey = "yapi.reminders.limitsOn"
    nonisolated static let maxPerDayKey = "yapi.reminders.maxPerDay"
    nonisolated static let quietStartKey = "yapi.reminders.quietStart"
    nonisolated static let quietEndKey = "yapi.reminders.quietEnd"

    @Published var isEnabled = false
    @Published var maxPerDay = 3
    @Published var quietStartHour = 22
    @Published var quietEndHour = 8

    private init() { loadSettings() }

    func loadSettings() {
        let d = UserDefaults.standard
        isEnabled = d.bool(forKey: Self.enabledKey)
        maxPerDay = (d.object(forKey: Self.maxPerDayKey) as? Int) ?? 3
        quietStartHour = (d.object(forKey: Self.quietStartKey) as? Int) ?? 22
        quietEndHour = (d.object(forKey: Self.quietEndKey) as? Int) ?? 8
    }

    func saveSettings() {
        let d = UserDefaults.standard
        d.set(isEnabled, forKey: Self.enabledKey)
        d.set(maxPerDay, forKey: Self.maxPerDayKey)
        d.set(quietStartHour, forKey: Self.quietStartKey)
        d.set(quietEndHour, forKey: Self.quietEndKey)
    }

    /// Read from any thread (NotificationService is not on the main actor).
    nonisolated static func currentLimits() -> MethodsLogic.ReminderLimits? {
        let d = UserDefaults.standard
        guard d.bool(forKey: enabledKey) else { return nil }
        return MethodsLogic.ReminderLimits(
            maxPerDay: (d.object(forKey: maxPerDayKey) as? Int) ?? 3,
            quietStartHour: (d.object(forKey: quietStartKey) as? Int) ?? 22,
            quietEndHour: (d.object(forKey: quietEndKey) as? Int) ?? 8
        )
    }
}
