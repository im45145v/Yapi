import Foundation
import SwiftData

@Model
final class Person {
    var id: UUID
    var name: String
    var extractedFrom: String // The original text where this person was mentioned
    var firstMentioned: Date
    
    init(name: String, extractedFrom: String) {
        self.id = UUID()
        self.name = name
        self.extractedFrom = extractedFrom
        self.firstMentioned = Date()
    }
}
