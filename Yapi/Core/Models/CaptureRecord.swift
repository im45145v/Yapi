import Foundation
import SwiftData

/// One capture stretch (a press of ⌘⇧Space, or one typed Return), kept so
/// Ashish can search what he said or typed later (Journal → Captures) and,
/// if he opted in to Patterns, see a calm count of how he captures.
///
/// Local only. Stores his words and which tasks came out of them.
@Model
final class CaptureRecord {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    /// What was heard or typed, before spelling corrections.
    var heardText: String = ""
    /// After "spelled your way" corrections. This is what was parsed.
    var text: String = ""
    var spoken: Bool = false
    /// BCP-47 code of the capture language setting at the time ("en-IN", "hi-IN").
    var languageCode: String = ""
    var taskCount: Int = 0
    /// Comma-separated task UUIDs (kept as text to stay migration-friendly).
    var taskIDsRaw: String = ""

    init(heardText: String, text: String, spoken: Bool, languageCode: String, taskIDs: [UUID]) {
        self.id = UUID()
        self.createdAt = Date()
        self.heardText = heardText
        self.text = text
        self.spoken = spoken
        self.languageCode = languageCode
        self.taskIDsRaw = taskIDs.map(\.uuidString).joined(separator: ",")
        self.taskCount = taskIDs.count
    }

    var taskIDs: [UUID] {
        get { taskIDsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
        set {
            taskIDsRaw = newValue.map(\.uuidString).joined(separator: ",")
            taskCount = newValue.count
        }
    }
}
