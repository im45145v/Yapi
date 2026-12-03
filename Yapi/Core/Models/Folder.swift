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

    init(name: String, colorHex: String, iconName: String, keywords: [String] = [], sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.keywords = keywords
        self.sortOrder = sortOrder
    }

    static let inboxName = FolderSeed.inboxName

    /// Fresh default folders. A function, not a shared static array, so every
    /// seed (first launch, after "delete all") inserts brand-new model objects.
    static func makeDefaults() -> [Folder] {
        FolderSeed.all.map {
            Folder(name: $0.name, colorHex: $0.colorHex, iconName: $0.iconName, keywords: $0.keywords, sortOrder: $0.sortOrder)
        }
    }
}
