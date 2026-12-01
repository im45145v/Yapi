import Foundation
import SwiftData
@preconcurrency import UserNotifications
import AppKit

/// Yapi's own little scheduler for habit reminders. No cron daemon, no
/// launchd, no network: while Yapi runs in the menu bar it keeps the next few
/// local notifications queued with UserNotifications.
///
/// - Only habits with reminders on AND a time he set get reminders.
/// - Each habit gets its next few times as one-shot notifications (so a day he
///   already checked off is skipped). macOS keeps queued notifications even
///   after Yapi quits, so a few days ahead still arrive; past that, they resume
///   the next time Yapi runs. A LaunchAgent could read `Habit.cron` later; none
///   is installed.
@MainActor
final class HabitReminderScheduler {
    static let shared = HabitReminderScheduler()

    nonisolated static let idPrefix = "habit-"
    /// macOS allows 64 pending requests per app. Leave room for task reminders.
    private let totalBudget = 40
    private let perHabit = 6

    private var timer: Timer?
    private var dayObserver: NSObjectProtocol?

    func start() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { _ in
            Task { @MainActor in HabitReminderScheduler.shared.refresh() }
        }
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            Task { @MainActor in HabitReminderScheduler.shared.refresh() }
        }
    }

    /// Clears Yapi's queued habit reminders and queues them again.
    func refresh() {
        let context = ModelStore.shared.mainContext
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let center = UNUserNotificationCenter.current()
        let now = Date()

        // Build the plan on the main actor, hand plain values to the center.
        var plan: [(id: String, title: String, at: Date)] = []
        for habit in habits where habit.remindersOn && !habit.isPaused {
            let times = habit.recurrence.upcoming(after: now, count: perHabit + 1)
                .filter { !habit.isDone(on: $0) && !habit.isSkipped(on: $0) }
                .prefix(perHabit)
            for (i, t) in times.enumerated() {
                plan.append((id: "\(Self.idPrefix)\(habit.id.uuidString)-\(i)", title: habit.title, at: t))
            }
        }
        plan.sort { $0.at < $1.at }
        let budgeted = Array(plan.prefix(totalBudget))
        let prefix = Self.idPrefix
        let body = Copy.habitReminderBody

        center.getPendingNotificationRequests { pending in
            let nc = UNUserNotificationCenter.current()
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            nc.removePendingNotificationRequests(withIdentifiers: old)
            for item in budgeted {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = body
                content.interruptionLevel = .passive
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.at)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                nc.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            }
        }
    }
}
