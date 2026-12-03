import Foundation
import SwiftData

/// Weekly review: pick 3 things for the week, no guilt
@Model
final class WeeklyPlan {
    var id: UUID = UUID()
    var weekStartDate: Date = Date()
    var createdAt: Date = Date()
    
    /// Up to 3 intentions for this week
    var intentions: [String] = []
    
    /// Optional reflection from last week (what went well, what to adjust)
    var lastWeekReflection: String = ""
    
    init(weekStartDate: Date, intentions: [String] = []) {
        self.id = UUID()
        self.weekStartDate = weekStartDate
        self.createdAt = Date()
        self.intentions = Array(intentions.prefix(3))
    }
    
    static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        MethodsLogic.weekStart(for: date, calendar: calendar)
    }
}
