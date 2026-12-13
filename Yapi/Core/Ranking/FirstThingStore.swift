import Foundation
import SwiftData

/// Reads and clears tomorrow's first thing. UserDefaults only, no SwiftData
/// fields. The rules (when the evening row shows, which day a pick is for,
/// when it is active or clears) live in FirstThingLogic.
enum FirstThingStore {
    /// The picked task, when it is for today, still open, and the feature is on.
    static func activeTask(in openTasks: [TaskItem], enabled: Bool, taskID: String, forDay: String, now: Date, calendar: Calendar = .current) -> TaskItem? {
        guard enabled, let id = UUID(uuidString: taskID) else { return nil }
        let task = openTasks.first { $0.id == id && !$0.completed && !$0.isResting }
        guard FirstThingLogic.isPickActive(forDay: forDay, taskIsOpen: task != nil, now: now, calendar: calendar) else { return nil }
        return task
    }

    /// The task's tiny next step, when it has one not yet done.
    static func tinyStep(of task: TaskItem) -> String? {
        let step = task.tinyNextStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !step.isEmpty, task.tinyStepCompletedAt == nil else { return nil }
        return step
    }

    /// Forgets the pick. Silent: nothing is shown or counted.
    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: FirstThingLogic.taskIDKey)
        defaults.removeObject(forKey: FirstThingLogic.forDayKey)
    }

    /// Forgets the pick when it is this task (done, or moved to tomorrow).
    static func clearIfPicked(_ task: TaskItem, defaults: UserDefaults = .standard) {
        if defaults.string(forKey: FirstThingLogic.taskIDKey) == task.id.uuidString {
            clear(defaults: defaults)
        }
    }

    /// Forgets the pick when it is this task and it is today's first thing
    /// (moved to tomorrow from the menu bar). A pick for tomorrow stays.
    static func clearIfActive(_ task: TaskItem, now: Date = Date(), calendar: Calendar = .current, defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: FirstThingLogic.taskIDKey) == task.id.uuidString else { return }
        let forDay = defaults.string(forKey: FirstThingLogic.forDayKey)
        if FirstThingLogic.isPickActive(forDay: forDay, taskIsOpen: true, now: now, calendar: calendar) {
            clear(defaults: defaults)
        }
    }

    /// Forgets a pick whose day has passed or whose task is done or gone.
    /// A pick for tomorrow with an open task stays. Runs when the menu bar
    /// window or Today appears.
    static func clearIfStale(context: ModelContext, now: Date = Date(), calendar: Calendar = .current, defaults: UserDefaults = .standard) {
        let idString = defaults.string(forKey: FirstThingLogic.taskIDKey) ?? ""
        let forDay = defaults.string(forKey: FirstThingLogic.forDayKey) ?? ""
        guard !idString.isEmpty || !forDay.isEmpty else { return }
        var open = false
        if let id = UUID(uuidString: idString) {
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate<TaskItem> { $0.id == id })
            do {
                if let task = try context.fetch(descriptor).first {
                    open = !task.completed && !task.isResting
                }
            } catch {
                return // can't tell; leave it for next time
            }
        }
        if FirstThingLogic.shouldClear(forDay: forDay, hasTaskID: !idString.isEmpty, taskIsOpen: open, now: now, calendar: calendar) {
            clear(defaults: defaults)
        }
    }
}
