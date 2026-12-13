import AppKit
import SwiftData
@preconcurrency import UserNotifications

/// Makes When / I'll plans fire on their cue. With Settings > When / I'll
/// plans on (off by default), Yapi listens for which app comes to the front
/// (NSWorkspace's own notification: no Accessibility, no AppleScript, no new
/// permission). When a plan says "When I open Xcode" and Xcode comes to the
/// front, one quiet notification shows the I'll step. At most once per task
/// per day, never in quiet hours, never opens a window. Nothing leaves the Mac.
@MainActor
final class CueWatcher {
    static let shared = CueWatcher()

    nonisolated static let enabledKey = "yapi.cues.nudgeOnAppOpen"
    nonisolated static let firedDayKey = "yapi.cues.firedDay"
    nonisolated static let firedIDsKey = "yapi.cues.firedIDs"
    nonisolated static let idPrefix = "cue-"

    private var observer: NSObjectProtocol?

    nonisolated static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    /// Starts or stops to match the Settings toggle. Called at launch and
    /// whenever the toggle changes.
    func syncWithSetting() {
        if Self.isEnabled { start() } else { stop() }
    }

    func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let name = app?.localizedName
            let bundleID = app?.bundleIdentifier
            MainActor.assumeIsolated {
                CueWatcher.shared.appDidActivate(name: name, bundleID: bundleID)
            }
        }
    }

    func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observer = nil
    }

    /// One app came to the front. Finds his open plans that name it and
    /// posts at most one quiet nudge.
    func appDidActivate(name: String?, bundleID: String?) {
        guard Self.isEnabled, let name, !name.isEmpty else { return }
        if let bundleID, bundleID == Bundle.main.bundleIdentifier { return }
        // Only with the notification permission he already gave; never asks.
        guard NotificationService.shared.isAuthorized else { return }

        let now = Date()
        let calendar = Calendar.current
        let today = CueMatcher.dayKey(for: now, calendar: calendar)
        let defaults = UserDefaults.standard
        var fired = CueMatcher.firedToday(
            storedDay: defaults.string(forKey: Self.firedDayKey),
            storedIDs: defaults.stringArray(forKey: Self.firedIDsKey) ?? [],
            today: today
        )
        // Same quiet hours as Settings > Gentle reminders (22 to 8 unless changed).
        let quietStart = (defaults.object(forKey: GentleReminderService.quietStartKey) as? Int) ?? 22
        let quietEnd = (defaults.object(forKey: GentleReminderService.quietEndKey) as? Int) ?? 8

        // Names to tell apps apart ("Code" vs "Visual Studio Code"). Running
        // apps are enough; /Applications is never scanned.
        var appNames = NSWorkspace.shared.runningApplications.compactMap { $0.localizedName }
        appNames.append(name)

        let context = ModelStore.shared.mainContext
        let open = (try? context.fetch(FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed },
            sortBy: [SortDescriptor(\.lastTouchedAt, order: .reverse)]))) ?? []

        for task in open where !task.implementationIntention.isEmpty {
            let parts = MethodsLogic.intentionParts(task.implementationIntention)
            guard let cueApp = CueMatcher.appCue(fromCue: parts.cue, installedApps: appNames),
                  cueApp.lowercased() == name.lowercased(),
                  CueMatcher.shouldNudge(
                    taskID: task.id,
                    firedToday: fired,
                    now: now,
                    quietStartHour: quietStart,
                    quietEndHour: quietEnd,
                    calendar: calendar
                  ) else { continue }

            post(taskID: task.id, title: task.title, action: parts.action)
            fired.insert(task.id)
            defaults.set(today, forKey: Self.firedDayKey)
            defaults.set(fired.map { $0.uuidString }, forKey: Self.firedIDsKey)
            // One nudge per app switch, so a busy app never brings a pile.
            break
        }
    }

    private func post(taskID: UUID, title: String, action: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        let step = MethodsLogic.intentionText(when: "", then: action)
        content.body = step.isEmpty ? Copy.cueNudgeFallbackBody : step
        // Passive: shows in Notification Center, no sound, no focus steal.
        content.interruptionLevel = .passive
        content.sound = nil
        let request = UNNotificationRequest(
            identifier: Self.idPrefix + taskID.uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
