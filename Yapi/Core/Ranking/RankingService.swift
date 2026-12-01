import Foundation
import SwiftData

/// Ranking for return-after-absence and the menu bar.
/// Order of care: real deadlines → people waiting → recently touched.
/// NO overdue counts, NO red, NO guilt.
final class RankingService {

    /// Top tasks to show after a gap (2+ days). Never more than 3.
    func getTopTasksForReturn(from context: ModelContext, maxTasks: Int = 3, now: Date = Date()) throws -> [TaskItem] {
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed && !$0.isResting }
        )
        let tasks = try context.fetch(descriptor)
        return Array(
            tasks
                .map { ($0, score($0, now: now)) }
                .sorted { $0.1 > $1.1 }
                .prefix(maxTasks)
                .map { $0.0 }
        )
    }

    func score(_ task: TaskItem, now: Date = Date()) -> Double {
        var score = 0.0
        if let day = task.day {
            let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: day).day ?? 0
            switch days {
            case ...0: score += 100 // today, or a day that slipped by (never labelled "overdue")
            case 1: score += 80
            case 2...3: score += 60
            case 4...7: score += 40
            default: score += 10
            }
        }
        if !task.people.isEmpty { score += 50 } // someone is waiting
        let daysSinceTouched = Calendar.current.dateComponents([.day], from: task.lastTouchedAt, to: now).day ?? 0
        score += max(0, 30 - Double(daysSinceTouched))
        score += min(Double(task.returnCount) * 5, 20) // coming back counts
        return score
    }

    /// Undated tasks untouched for 2+ weeks quietly rest instead of piling up.
    func autoRestStaleTasks(in context: ModelContext, threshold: TimeInterval = 14 * 24 * 60 * 60) throws {
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { !$0.completed && !$0.isResting && $0.scheduledDate == nil && $0.scheduledTime == nil }
        )
        let now = Date()
        for task in try context.fetch(descriptor) where now.timeIntervalSince(task.lastTouchedAt) > threshold {
            task.isResting = true
        }
        try context.save()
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
