import Foundation
import SwiftData

/// Carries out "I finished the Maggi" / "move X to tomorrow" / "skip almonds
/// today" on items that already exist. Nothing new is created, so saying it
/// twice never makes a duplicate. Every change can be undone.
@MainActor
enum CaptureActions {
    struct Outcome {
        let label: String
        let icon: String
        /// nil when nothing matched (nothing changed, nothing to undo).
        let revert: (() -> Void)?
    }

    private enum Target {
        case task(TaskItem)
        case habit(Habit)
    }

    /// What would happen, for the live preview. Changes nothing.
    static func preview(_ command: CaptureCommand, context: ModelContext, now: Date = Date()) -> String {
        guard let target = find(command, context: context, now: now) else {
            return String(format: Copy.actionNotFound, command.query)
        }
        return label(command, target: target, now: now)
    }

    static func apply(_ command: CaptureCommand, context: ModelContext, now: Date = Date()) -> Outcome {
        guard let target = find(command, context: context, now: now) else {
            return Outcome(label: String(format: Copy.actionNotFound, command.query), icon: "questionmark.circle", revert: nil)
        }
        let text = label(command, target: target, now: now)
        switch (command, target) {
        case (.complete, .task(let task)):
            // Ticking the task a focus session is on ends that session
            // (FocusSessions.endIfFocusing). Remember it, so Undo can let it
            // run on as if the tick never happened.
            let focusing = FocusSessions.sessionFocusing(on: task)
            task.complete()
            NotificationService.shared.cancelReminders(for: task)
            return Outcome(label: text, icon: "checkmark.circle.fill", revert: {
                guard !CaptureActions.isGone(task) else { return }
                task.reopen()
                NotificationService.shared.scheduleReminders(for: task)
                if let focusing {
                    FocusSessions.resumeAfterUndo(focusing)
                }
            })
        case (.complete, .habit(let habit)):
            let wasDone = habit.isDone(on: now)
            if !wasDone { habit.toggle(on: now) }
            HabitReminderScheduler.shared.refresh()
            return Outcome(label: text, icon: "checkmark.circle.fill", revert: {
                guard !CaptureActions.isGone(habit) else { return }
                if !wasDone && habit.isDone(on: now) { habit.toggle(on: now) }
                HabitReminderScheduler.shared.refresh()
            })
        case (.move(_, let to), .task(let task)):
            let oldDate = task.scheduledDate, oldTime = task.scheduledTime, oldRest = task.isResting
            let placed = to.resolve(now: now, currentTime: task.scheduledTime)
            task.scheduledDate = placed.day
            task.scheduledTime = placed.time
            task.isResting = false
            if to.hour != nil { task.remindMe = true }
            task.touch()
            NotificationService.shared.scheduleReminders(for: task)
            return Outcome(label: text, icon: "arrow.turn.down.right", revert: {
                guard !CaptureActions.isGone(task) else { return }
                task.scheduledDate = oldDate
                task.scheduledTime = oldTime
                task.isResting = oldRest
                NotificationService.shared.scheduleReminders(for: task)
            })
        case (.skipToday, .habit(let habit)):
            let was = habit.isSkipped(on: now)
            habit.setSkipped(true, on: now)
            HabitReminderScheduler.shared.refresh()
            return Outcome(label: text, icon: "moon.zzz", revert: {
                guard !CaptureActions.isGone(habit) else { return }
                habit.setSkipped(was, on: now)
                HabitReminderScheduler.shared.refresh()
            })
        case (.skipToday, .task(let task)):
            // Skipping a task today means tomorrow, kindly.
            let oldDate = task.scheduledDate, oldTime = task.scheduledTime
            task.moveToTomorrow()
            NotificationService.shared.scheduleReminders(for: task)
            return Outcome(label: text, icon: "moon.zzz", revert: {
                guard !CaptureActions.isGone(task) else { return }
                task.scheduledDate = oldDate
                task.scheduledTime = oldTime
                NotificationService.shared.scheduleReminders(for: task)
            })
        default:
            return Outcome(label: String(format: Copy.actionNotFound, command.query), icon: "questionmark.circle", revert: nil)
        }
    }

    /// True when the task or habit was deleted after the change (from Today
    /// or Habits) while Undo was still offered. Its undo then has nothing to
    /// put back, and reading or writing a deleted model stops the app. Same
    /// check as FocusSessions.resumeAfterUndo.
    nonisolated static func isGone<M: PersistentModel>(_ model: M) -> Bool {
        model.isDeleted || model.modelContext == nil
    }

    private static func label(_ command: CaptureCommand, target: Target, now: Date) -> String {
        let title: String
        switch target {
        case .task(let t): title = t.title
        case .habit(let h): title = h.title
        }
        switch command {
        case .complete:
            return String(format: Copy.actionDone, title)
        case .move(_, let to):
            var currentTime: Date?
            if case .task(let t) = target { currentTime = t.scheduledTime }
            let placed = to.resolve(now: now, currentTime: currentTime)
            let when = Format.when(day: placed.day, time: placed.time, now: now) ?? ""
            return String(format: Copy.actionMoved, title, when)
        case .skipToday:
            if case .task = target { return String(format: Copy.actionSkippedTask, title) }
            return String(format: Copy.actionSkipped, title)
        }
    }

    private static func find(_ command: CaptureCommand, context: ModelContext, now: Date) -> Target? {
        let open = ((try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { !$0.completed }))) ?? [])
        // Today's first, then soonest, then newest captured.
        let tasks = open.sorted { a, b in
            let at = a.isOn(day: now), bt = b.isOn(day: now)
            if at != bt { return at }
            switch (a.scheduledTime, b.scheduledTime) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.createdAt > b.createdAt
            }
        }
        let habits = ((try? context.fetch(FetchDescriptor<Habit>())) ?? []).filter { !$0.isPaused }
            .sorted { a, b in
                let ao = a.occurs(on: now), bo = b.occurs(on: now)
                return ao && !bo
            }
        let taskCands = tasks.map { ItemMatcher.Candidate(id: $0.id, title: $0.title) }
        let habitCands = habits.map { ItemMatcher.Candidate(id: $0.id, title: $0.title) }

        func task(_ id: UUID?) -> Target? { id.flatMap { id in tasks.first { $0.id == id } }.map { Target.task($0) } }
        func habit(_ id: UUID?) -> Target? { id.flatMap { id in habits.first { $0.id == id } }.map { Target.habit($0) } }

        switch command {
        case .complete(let q):
            return task(ItemMatcher.best(q, in: taskCands)) ?? habit(ItemMatcher.best(q, in: habitCands.filter { c in habits.first { $0.id == c.id }?.occurs(on: now) == true }))
        case .move(let q, _):
            return task(ItemMatcher.best(q, in: taskCands))
        case .skipToday(let q):
            return habit(ItemMatcher.best(q, in: habitCands.filter { c in habits.first { $0.id == c.id }?.occurs(on: now) == true })) ?? task(ItemMatcher.best(q, in: taskCands))
        }
    }
}

/// The last thing captured, so Undo still works after the bar faded away
/// (menu bar → "Undo last capture" for 10 minutes).
@MainActor
final class RecentCapture: ObservableObject {
    static let shared = RecentCapture()
    static let keepFor: TimeInterval = 10 * 60

    struct Entry {
        var summary: String
        var taskIDs: [UUID] = []
        var habitIDs: [UUID] = []
        var recordIDs: [UUID] = []
        var segments: [String] = []
        var reverts: [() -> Void] = []
        var sessionStart: Date
        var savedAt: Date
    }

    @Published private(set) var entry: Entry?

    func set(_ entry: Entry?) { self.entry = entry }

    func isFresh(now: Date = Date()) -> Bool {
        guard let entry else { return false }
        return now.timeIntervalSince(entry.savedAt) < Self.keepFor
    }

    /// Takes back everything from the last capture: new tasks and habits go,
    /// changes to existing ones are reversed, and people first named in it
    /// (with no other tasks) go too. Older things are never touched.
    func undo(context: ModelContext? = nil) {
        guard let entry else { return }
        let context = context ?? ModelStore.shared.mainContext
        for revert in entry.reverts.reversed() { revert() }
        Self.remove(taskIDs: entry.taskIDs, habitIDs: entry.habitIDs, recordIDs: entry.recordIDs,
                    segments: entry.segments, since: entry.sessionStart, context: context)
        self.entry = nil
    }

    static func remove(taskIDs: [UUID], habitIDs: [UUID], recordIDs: [UUID], segments: [String], since: Date, context: ModelContext) {
        for id in taskIDs {
            let d = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
            if let task = try? context.fetch(d).first {
                NotificationService.shared.cancelReminders(for: task)
                context.delete(task)
            }
        }
        for id in habitIDs {
            let d = FetchDescriptor<Habit>(predicate: #Predicate { $0.id == id })
            if let habit = try? context.fetch(d).first { context.delete(habit) }
        }
        for id in recordIDs {
            let d = FetchDescriptor<CaptureRecord>(predicate: #Predicate { $0.id == id })
            if let record = try? context.fetch(d).first { context.delete(record) }
        }
        try? context.save()
        let sources = Set(segments)
        let people = (try? context.fetch(FetchDescriptor<Person>())) ?? []
        for person in people where person.tasks.isEmpty && person.firstMentioned >= since && sources.contains(person.extractedFrom) {
            context.delete(person)
        }
        try? context.save()
        if !habitIDs.isEmpty { HabitReminderScheduler.shared.refresh() }
    }
}
