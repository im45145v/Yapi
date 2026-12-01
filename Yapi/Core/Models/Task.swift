import Foundation
import SwiftData

@Model
final class Task {
    var id: UUID
    var title: String
    var notes: String
    var createdAt: Date
    var scheduledDate: Date?
    var scheduledTime: Date?
    var duration: TimeInterval // in seconds
    var completed: Bool
    var completedAt: Date?
    
    // Difficulty tracking for pet reactions
    var markedAsHard: Bool
    var returnCount: Int // how many times user came back to this task
    
    // Parsed metadata
    var inferredFolder: String?
    var folder: Folder?
    var people: [Person]
    
    // For return-after-absence ranking
    var lastTouchedAt: Date
    var hasDeadline: Bool {
        scheduledDate != nil
    }
    
    // Auto-resting for stale tasks
    var isResting: Bool
    
    init(
        title: String,
        notes: String = "",
        scheduledDate: Date? = nil,
        scheduledTime: Date? = nil,
        duration: TimeInterval = 1800, // 30 min default
        inferredFolder: String? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.notes = notes
        self.createdAt = Date()
        self.scheduledDate = scheduledDate
        self.scheduledTime = scheduledTime
        self.duration = duration
        self.completed = false
        self.markedAsHard = false
        self.returnCount = 0
        self.inferredFolder = inferredFolder
        self.people = []
        self.lastTouchedAt = Date()
        self.isResting = false
    }
    
    func touch() {
        lastTouchedAt = Date()
    }
    
    func incrementReturn() {
        returnCount += 1
        touch()
    }
    
    func complete() {
        completed = true
        completedAt = Date()
        touch()
    }
}
