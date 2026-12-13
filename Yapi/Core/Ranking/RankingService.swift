import Foundation
import SwiftData

/// Ranking for return-after-absence and the menu bar.
/// Order of care: real deadlines, then people waiting, then recently touched
/// (the scoring itself lives in ReturnLogic so it can be checked without SwiftData).
/// NO overdue counts, NO red, NO guilt.
final class RankingService {

    /// Top tasks to show after a gap (2+ calendar days). Never more than 3.
    func getTopTasksForReturn(from context: ModelContext, maxTasks: Int = ReturnLogic.maxReturnTasks, now: Date = Date()) throws -> [TaskItem] {
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed && !$0.isResting }
        )
        return topTasksForReturn(in: try context.fetch(descriptor), maxTasks: maxTasks, now: now)
    }

    /// The same ranking over tasks already in hand (Today's open tasks), so
    /// the welcome back card follows a tick anywhere in Today. Completed and
    /// resting tasks are left out.
    func topTasksForReturn(in tasks: [TaskItem], maxTasks: Int = ReturnLogic.maxReturnTasks, now: Date = Date()) -> [TaskItem] {
        let open = tasks.filter { !$0.completed && !$0.isResting }
        var byID: [UUID: TaskItem] = [:]
        for task in open where byID[task.id] == nil { byID[task.id] = task }
        let best = ReturnLogic.top(open.map { candidate(for: $0, now: now) }, max: maxTasks)
        return best.compactMap { byID[$0.id] }
    }

    /// The plain values the ranking reads from a task (see ReturnLogic).
    func candidate(for task: TaskItem, now: Date = Date(), calendar: Calendar = .current) -> ReturnCandidate {
        ReturnCandidate(
            id: task.id,
            day: task.day,
            hasPeople: !task.people.isEmpty,
            lastTouchedAt: task.lastTouchedAt,
            returnCount: task.returnCount,
            createdAt: task.createdAt,
            now: now,
            calendar: calendar
        )
    }

    /// Up to three tasks to offer as tomorrow's first thing, best first.
    /// Ranked as of the start of `day` (the day the pick is for), so a task
    /// on that day counts as due then. Completed and resting tasks are left out.
    func firstThingSuggestions(in tasks: [TaskItem], for day: Date, calendar: Calendar = .current) -> [TaskItem] {
        let start = calendar.startOfDay(for: day)
        var byID: [UUID: TaskItem] = [:]
        for task in tasks where byID[task.id] == nil { byID[task.id] = task }
        let choices: [FirstThingChoice] = byID.values.map { (task: TaskItem) -> FirstThingChoice in
            FirstThingChoice(candidate: candidate(for: task, now: start, calendar: calendar),
                             completed: task.completed || task.isResting)
        }
        return FirstThingLogic.suggestions(choices).compactMap { byID[$0] }
    }

    func score(_ task: TaskItem, now: Date = Date()) -> Double {
        candidate(for: task, now: now).score
    }

    /// Undated tasks untouched for 2+ weeks quietly rest instead of piling up.
    /// Nothing is deleted. Runs at launch and on the first visit of each day.
    func autoRestStaleTasks(in context: ModelContext, threshold: TimeInterval = ReturnLogic.staleThreshold, now: Date = Date()) throws {
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed && !$0.isResting && $0.scheduledDate == nil && $0.scheduledTime == nil }
        )
        var changed = false
        for task in try context.fetch(descriptor)
        where ReturnLogic.shouldRest(lastTouched: task.lastTouchedAt, isDated: task.hasDeadline, now: now, threshold: threshold) {
            task.isResting = true
            changed = true
        }
        if changed { try context.save() }
    }

    /// The task happening right now, if any.
    func currentTask(in tasks: [TaskItem], now: Date = Date()) -> TaskItem? {
        tasks.first { task in
            guard !task.completed, let start = task.scheduledTime, let end = task.endTime else { return false }
            return start <= now && now < end
        }
    }

    /// The next timed task after now.
    func nextTask(in tasks: [TaskItem], now: Date = Date()) -> TaskItem? {
        tasks
            .filter { !$0.completed && !$0.isResting && ($0.scheduledTime ?? .distantPast) > now }
            .min { ($0.scheduledTime ?? .distantFuture) < ($1.scheduledTime ?? .distantFuture) }
    }
}
