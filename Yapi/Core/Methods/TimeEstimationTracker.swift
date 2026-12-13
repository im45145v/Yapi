import Foundation
import SwiftData

/// Time estimation practice (time blindness): he guesses how long a task will
/// take; when he finishes it, Yapi notes how long it really took. Patterns
/// shows a gentle summary. Nothing leaves the Mac.
enum TimeEstimationTracker {
    typealias EstimateRecord = MethodsLogic.EstimateRecord
    typealias WeeklyInsight = MethodsLogic.EstimateInsight

    /// Completed tasks with both a guess and an actual time, from the last weeks.
    static func gatherRecords(from tasks: [TaskItem], weeks: Int = 1, now: Date = Date()) -> [EstimateRecord] {
        let cutoff = now.addingTimeInterval(TimeInterval(-weeks * 7 * 86400))
        return tasks.compactMap { task -> EstimateRecord? in
            guard task.completed, task.estimatedMinutes > 0, task.actualMinutes > 0,
                  let recordedAt = task.estimateRecordedAt, recordedAt >= cutoff else { return nil }
            return EstimateRecord(estimated: task.estimatedMinutes, actual: task.actualMinutes, date: recordedAt)
        }
    }

    static func weeklyInsight(from records: [EstimateRecord]) -> WeeklyInsight? {
        MethodsLogic.estimateInsight(from: records)
    }
}
