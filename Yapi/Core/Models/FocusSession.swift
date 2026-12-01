import Foundation
import SwiftData

@Model
final class FocusSession {
    var id: UUID
    var task: Task?
    var startTime: Date
    var endTime: Date?
    var plannedDuration: TimeInterval // seconds
    var actualDuration: TimeInterval // seconds
    var intent: String // "I'm going to..."
    var completed: Bool
    var endedEarly: Bool
    
    init(task: Task?, intent: String, plannedDuration: TimeInterval) {
        self.id = UUID()
        self.task = task
        self.intent = intent
        self.plannedDuration = plannedDuration
        self.startTime = Date()
        self.actualDuration = 0
        self.completed = false
        self.endedEarly = false
    }
    
    func end(early: Bool = false) {
        endTime = Date()
        actualDuration = endTime!.timeIntervalSince(startTime)
        endedEarly = early
        completed = true
    }
    
    var actualDurationFormatted: String {
        let minutes = Int(actualDuration / 60)
        return "\(minutes) minute\(minutes == 1 ? "" : "s")"
    }
}
