import Foundation

/// Plain value version of the default folders. Parsers use this so they never
/// need a SwiftData context (and never touch unmanaged model objects).
struct FolderSeed: Hashable {
    let name: String
    let colorHex: String
    let iconName: String
    let keywords: [String]
    let sortOrder: Int
    /// The on-device model's fixed key for a default folder ("work",
    /// "friends"...). Kept through renames. Nil for folders he makes himself.
    var modelKey: String? = nil

    static let inboxName = "Inbox"

    static let all: [FolderSeed] = [
        FolderSeed(
            name: "University",
            colorHex: "#7C8CE0",
            iconName: "book.fill",
            keywords: ["iim", "iim ranchi", "class", "classes", "bipa", "dipl", "marketing", "analytics", "assignment",
                       "exam", "quiz", "submission", "submit", "lecture", "course", "professor", "prof", "case study",
                       "syllabus", "midterm", "endterm", "group project", "presentation", "ppt"],
            sortOrder: 0,
            modelKey: "university"
        ),
        FolderSeed(
            name: "Work",
            colorHex: "#E9A86A",
            iconName: "briefcase.fill",
            keywords: ["interview", "job", "jobs", "resume", "cv", "pr", "pull request", "engineering", "mba project",
                       "career", "application", "apply", "recruiter", "internship", "placement", "client", "standup",
                       "deploy", "bug", "code", "linkedin"],
            sortOrder: 1,
            modelKey: "work"
        ),
        FolderSeed(
            name: "Friends",
            colorHex: "#7CC9A0",
            iconName: "person.3.fill",
            keywords: ["hackathon", "community", "promptwars", "meetup", "hangout", "party", "dinner with",
                       "movie", "game night", "trip", "birthday"],
            sortOrder: 2,
            modelKey: "friends"
        ),
        FolderSeed(
            name: "Relationships",
            colorHex: "#D99AB8", // soft rose, deliberately not red
            iconName: "heart.fill",
            keywords: ["mom", "mother", "mummy", "dad", "father", "papa", "sister", "brother", "family", "home",
                       "anniversary", "date night"],
            sortOrder: 3,
            modelKey: "relationships"
        ),
        FolderSeed(
            name: inboxName,
            colorHex: "#9A9AA3",
            iconName: "tray.fill",
            keywords: [],
            sortOrder: 99,
            modelKey: "inbox"
        )
    ]

    /// The folder with this name as it is now (his renames and own folders
    /// included), not only the defaults.
    static func named(_ name: String?) -> FolderSeed? {
        FolderCatalog.named(name)
    }

    /// One of the five defaults by name, ignoring his changes.
    static func defaultNamed(_ name: String?) -> FolderSeed? {
        guard let name else { return nil }
        return all.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }
}
