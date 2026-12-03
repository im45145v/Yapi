import Foundation
import SwiftData

/// Flexible pomodoro session: 10/15/25 min choices, hyperfocus-friendly
@Model
final class PomodoroSession {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var endedAt: Date?
    var plannedDuration: Int = 1500  // seconds: 10/15/25 minutes
    var actualDuration: Int = 0
    /// User chose to keep going instead of taking a break (hyperfocus mode)
    var keptGoing: Bool = false
    var completedFullDuration: Bool = false
    
    /// Optional task this session was for
    var taskTitle: String = ""

    /// Body doubling: what he said he'd work on, and how it went. Both optional.
    var intention: String = ""
    var checkIn: String = ""
    
    init(plannedDuration: Int, taskTitle: String = "") {
        self.id = UUID()
        self.startedAt = Date()
        self.plannedDuration = plannedDuration
        self.taskTitle = taskTitle
    }
    
    func end(keptGoing: Bool = false) {
        let now = Date()
        self.endedAt = now
        self.actualDuration = Int(now.timeIntervalSince(startedAt))
        self.keptGoing = keptGoing
        self.completedFullDuration = actualDuration >= plannedDuration
    }
}
