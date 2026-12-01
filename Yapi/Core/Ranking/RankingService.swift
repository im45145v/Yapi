import Foundation
import SwiftData

// Service for ranking tasks on return-after-absence
// Prioritizes: real deadlines → people waiting → recently touched
// NO overdue counts, NO red indicators, NO guilt

class RankingService {
    
    // Return top 3 tasks after a gap (2+ days)
    func getTopTasksForReturn(from context: ModelContext, maxTasks: Int = 3) throws -> [Task] {
        let descriptor = FetchDescriptor<Task>(
            predicate: #Predicate { !$0.completed && !$0.isResting },
            sortBy: [SortDescriptor(\Task.lastTouchedAt, order: .reverse)]
        )
        
        let allTasks = try context.fetch(descriptor)
        
        // Score each task
        let scored = allTasks.map { task in
            (task: task, score: scoreTaskForReturn(task))
        }
        
        // Sort by score (highest first) and take top N
        let topTasks = scored
            .sorted { $0.score > $1.score }
            .prefix(maxTasks)
            .map { $0.task }
        
        return Array(topTasks)
    }
    
    // Scoring logic for return flow
    private func scoreTaskForReturn(_ task: Task) -> Double {
        var score = 0.0
        
        // Real deadlines (most important)
        if let scheduledDate = task.scheduledDate {
            let daysUntil = Calendar.current.dateComponents([.day], from: Date(), to: scheduledDate).day ?? 0
            
            if daysUntil <= 0 {
                score += 100.0 // Today or past (but not shown as "overdue")
            } else if daysUntil == 1 {
                score += 80.0 // Tomorrow
            } else if daysUntil <= 3 {
                score += 60.0 // Within 3 days
            } else if daysUntil <= 7 {
                score += 40.0 // This week
            }
        }
        
        // People waiting (someone mentioned in task)
        if !task.people.isEmpty {
            score += 50.0
        }
        
        // Recently touched (recency bonus)
        let daysSinceTouched = Calendar.current.dateComponents([.day], from: task.lastTouchedAt, to: Date()).day ?? 0
        let recencyScore = max(0, 30.0 - Double(daysSinceTouched))
        score += recencyScore
        
        // Multiple returns show engagement
        if task.returnCount > 0 {
            score += min(Double(task.returnCount) * 5.0, 20.0)
        }
        
        return score
    }
    
    // Auto-rest old undated tasks (called periodically)
    func autoRestStaleTasks(from context: ModelContext, threshold: TimeInterval = 14 * 24 * 60 * 60) throws {
        // Tasks with no scheduled date that haven't been touched in 2+ weeks → resting
        let descriptor = FetchDescriptor<Task>(
            predicate: #Predicate { !$0.completed && !$0.isResting && $0.scheduledDate == nil }
        )
        
        let tasks = try context.fetch(descriptor)
        let now = Date()
        
        for task in tasks {
            let timeSinceTouched = now.timeIntervalSince(task.lastTouchedAt)
            if timeSinceTouched > threshold {
                task.isResting = true
            }
        }
        
        try context.save()
    }
    
    // Get the "next up" task for menu bar display
    func getNextTask(from context: ModelContext) throws -> Task? {
        let now = Date()
        
        // Get upcoming scheduled tasks
        let descriptor = FetchDescriptor<Task>(
            predicate: #Predicate { !$0.completed && !$0.isResting && $0.scheduledTime != nil },
            sortBy: [SortDescriptor(\Task.scheduledTime)]
        )
        
        let tasks = try context.fetch(descriptor)
        
        // Find next upcoming task (after now)
        return tasks.first { task in
            if let scheduledTime = task.scheduledTime {
                return scheduledTime > now
            }
            return false
        }
    }
}
