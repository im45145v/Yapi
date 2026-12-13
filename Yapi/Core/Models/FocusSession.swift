import Foundation
import SwiftData

@Model
final class FocusSession {
    var id: UUID = UUID()
    var task: TaskItem?
    var startTime: Date = Date()
    var endTime: Date?
    var plannedDuration: TimeInterval = 1500 // seconds
    var actualDuration: TimeInterval = 0 // seconds
    var intent: String = "" // "I'm going to..."
    var completed: Bool = false
    var endedEarly: Bool = false

    init(task: TaskItem?, intent: String, plannedDuration: TimeInterval) {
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
        let now = Date()
        endTime = now
        actualDuration = max(0, now.timeIntervalSince(startTime))
        endedEarly = early
        completed = true
    }

    var actualDurationFormatted: String {
        Format.minutes(actualDuration)
    }
}
