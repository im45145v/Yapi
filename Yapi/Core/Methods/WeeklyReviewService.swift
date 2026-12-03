import Foundation
import SwiftData

/// Weekly review (5 min): pick 3 things for the week, no guilt list of misses
enum WeeklyReviewService {
    
    struct ReviewData {
        let currentWeekStart: Date
        let lastWeekTasks: [TaskItem]
        let lastWeekHabits: [(Habit, Int, Int)]  // habit, completed, total
        let lastWeekPlan: WeeklyPlan?
        
        var completedTasksCount: Int {
            lastWeekTasks.filter { $0.completed }.count
        }
        
        var totalTasksCount: Int {
            lastWeekTasks.count
        }
    }
    
    /// Gather data for weekly review
    static func gatherReviewData(
        tasks: [TaskItem],
        habits: [Habit],
        plans: [WeeklyPlan],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ReviewData {
        let weekStart = WeeklyPlan.weekStart(for: now, calendar: calendar)
        let lastWeekStart = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
        let lastWeekEnd = calendar.date(byAdding: .day, value: -1, to: weekStart) ?? weekStart
        
        let lastWeekTasks = tasks.filter { task in
            guard let day = task.day else { return false }
            return day >= lastWeekStart && day <= lastWeekEnd
        }
        
        let lastWeekHabits: [(Habit, Int, Int)] = habits.map { habit in
            var completedDays = 0
            var totalDays = 0
            
            var checkDate = lastWeekStart
            while checkDate <= lastWeekEnd {
                if habit.occurs(on: checkDate) {
                    totalDays += 1
                    if habit.isDone(on: checkDate) {
                        completedDays += 1
                    }
                }
                checkDate = calendar.date(byAdding: .day, value: 1, to: checkDate) ?? checkDate
            }
            
            return (habit, completedDays, totalDays)
        }.filter { $0.2 > 0 }
        
        let lastWeekPlan = plans.first { plan in
            calendar.isDate(plan.weekStartDate, equalTo: lastWeekStart, toGranularity: .day)
        }
        
        return ReviewData(
            currentWeekStart: weekStart,
            lastWeekTasks: lastWeekTasks,
            lastWeekHabits: lastWeekHabits,
            lastWeekPlan: lastWeekPlan
        )
    }
    
    /// Generate encouraging summary (no guilt)
    static func encouragingSummary(for data: ReviewData) -> String {
        var parts: [String] = []
        
        if data.completedTasksCount > 0 {
            parts.append("You completed \(data.completedTasksCount) things")
        }
        
        let habitsDone = data.lastWeekHabits.filter { $0.1 > 0 }.count
        if habitsDone > 0 {
            parts.append("kept up with \(habitsDone) habits")
        }
        
        if parts.isEmpty {
            return "A fresh week ahead. That's okay."
        } else {
            return parts.joined(separator: " and ") + ". Nice work."
        }
    }
    
    /// Suggest focus areas based on what was hard or incomplete
    static func suggestFocusAreas(from data: ReviewData) -> [String] {
        var suggestions: [String] = []
        
        let hardTasks = data.lastWeekTasks.filter { $0.markedAsHard && !$0.completed }
        if !hardTasks.isEmpty {
            suggestions.append("Break down: \(hardTasks.first?.title ?? "that hard task")")
        }
        
        let returnedTo = data.lastWeekTasks.filter { $0.returnCount > 2 && !$0.completed }
        if !returnedTo.isEmpty {
            suggestions.append("Keep showing up for: \(returnedTo.first?.title ?? "that one")")
        }
        
        return suggestions
    }
}
