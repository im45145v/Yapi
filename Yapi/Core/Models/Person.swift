import Foundation
import SwiftData

@Model
final class Person {
    var id: UUID = UUID()
    var name: String = ""
    var extractedFrom: String = "" // The original text where this person was mentioned
    var firstMentioned: Date = Date()
    /// Many-to-many with TaskItem.people (one person can be in many tasks).
    var tasks: [TaskItem] = []

    init(name: String, extractedFrom: String) {
        self.id = UUID()
        self.name = name
        self.extractedFrom = extractedFrom
        self.firstMentioned = Date()
    }
}
