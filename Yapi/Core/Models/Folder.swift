import Foundation
import SwiftData

@Model
final class Folder {
    var id: UUID = UUID()
    var name: String = ""
    var colorHex: String = "#828282" // Soft, low-saturation colour coding
    var iconName: String = "tray.fill" // SF Symbol name
    var keywords: [String] = [] // Whole-word, case-insensitive auto-classification
    var sortOrder: Int = 0
    /// The on-device model's fixed key for a default folder ("work",
    /// "friends"...), kept when he renames it. Nil for his own folders.
    /// Has a default, so the store migrates lightly.
    var modelKey: String? = nil

    init(name: String, colorHex: String, iconName: String, keywords: [String] = [], sortOrder: Int = 0, modelKey: String? = nil) {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.keywords = keywords
        self.sortOrder = sortOrder
        self.modelKey = modelKey
    }

    static let inboxName = FolderSeed.inboxName

    var isInbox: Bool { name == Folder.inboxName }

    /// Plain value copy for the parsers and colours.
    var seed: FolderSeed {
        FolderSeed(name: name, colorHex: colorHex, iconName: iconName, keywords: keywords, sortOrder: sortOrder, modelKey: modelKey)
    }

    /// Fresh default folders. A function, not a shared static array, so every
    /// seed (first launch, after "delete all") inserts brand-new model objects.
    static func makeDefaults() -> [Folder] {
        FolderSeed.all.map {
            Folder(name: $0.name, colorHex: $0.colorHex, iconName: $0.iconName, keywords: $0.keywords, sortOrder: $0.sortOrder, modelKey: $0.modelKey)
        }
    }
}
