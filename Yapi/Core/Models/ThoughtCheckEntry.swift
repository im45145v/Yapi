import Foundation
import SwiftData

/// CBT thought check for procrastination: What's the worry? What's kinder? Smallest step?
@Model
final class ThoughtCheckEntry {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    
    /// The task or situation this was about
    var aboutWhat: String = ""
    
    /// What's the worry?
    var worry: String = ""
    
    /// What's a kinder version of that thought?
    var kinderThought: String = ""
    
    /// What's the smallest step you could take?
    var smallestStep: String = ""
    
    init(aboutWhat: String = "", worry: String = "", kinderThought: String = "", smallestStep: String = "") {
        self.id = UUID()
        self.createdAt = Date()
        self.aboutWhat = aboutWhat
        self.worry = worry
        self.kinderThought = kinderThought
        self.smallestStep = smallestStep
    }
}
