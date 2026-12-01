import Foundation
import SwiftData

@Model
final class Folder {
    var id: UUID
    var name: String
    var colorHex: String // Hex color for visual coding
    var iconName: String // SF Symbol name
    var keywords: [String] // For auto-classification
    var sortOrder: Int
    
    init(name: String, colorHex: String, iconName: String, keywords: [String] = [], sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.keywords = keywords
        self.sortOrder = sortOrder
    }
    
    // Default folders for Ashish
    static let defaultFolders: [Folder] = [
        Folder(
            name: "University",
            colorHex: "#6B7FD7",
            iconName: "book.fill",
            keywords: ["IIM", "class", "BIPA", "DIPL", "marketing", "analytics", "assignment", "exam", "submission", "lecture", "course"],
            sortOrder: 0
        ),
        Folder(
            name: "Work",
            colorHex: "#F2994A",
            iconName: "briefcase.fill",
            keywords: ["interview", "job", "resume", "PR", "engineering", "MBA project", "career", "application"],
            sortOrder: 1
        ),
        Folder(
            name: "Friends",
            colorHex: "#6FCF97",
            iconName: "person.3.fill",
            keywords: ["hackathon", "community", "PromptWars", "meetup", "hangout"],
            sortOrder: 2
        ),
        Folder(
            name: "Relationships",
            colorHex: "#EB5757",
            iconName: "heart.fill",
            keywords: ["Mom", "mother", "sister", "family"],
            sortOrder: 3
        ),
        Folder(
            name: "Inbox",
            colorHex: "#828282",
            iconName: "tray.fill",
            keywords: [],
            sortOrder: 99
        )
    ]
}
