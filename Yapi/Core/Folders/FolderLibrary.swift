import Foundation

/// The folders Yapi sorts captures into, as plain values.
///
/// SwiftData owns the real `Folder` rows. The parsers, the merge rules and the
/// folder colours read this copy instead, so they never need a model context
/// and stay testable on Linux. The app refreshes it on launch and after every
/// folder change (`FolderStore.refreshCatalog`). Until then it holds the five
/// defaults.
enum FolderCatalog {
    private static let lock = NSLock()
    private static var folders: [FolderSeed] = FolderSeed.all

    static var current: [FolderSeed] {
        lock.lock(); defer { lock.unlock() }
        return folders
    }

    static func set(_ newValue: [FolderSeed]) {
        let sorted = newValue.sorted { $0.sortOrder < $1.sortOrder }
        lock.lock(); defer { lock.unlock() }
        folders = sorted.isEmpty ? FolderSeed.all : sorted
    }

    /// Back to the five defaults (used by checks and after "Delete all").
    static func reset() { set(FolderSeed.all) }

    static func named(_ name: String?) -> FolderSeed? {
        guard let name else { return nil }
        return current.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// The folder the on-device model means by one of its fixed keys
    /// ("work", "friends"...). Follows renames; nil if he removed that folder.
    static func name(forModelKey key: String) -> String? {
        let key = key.lowercased()
        if key == "inbox" { return FolderSeed.inboxName }
        return current.first { $0.modelKey == key }?.name
    }

    /// True for a folder he made himself (the model can't know about it).
    static func isOwnFolder(_ name: String?) -> Bool {
        guard let seed = named(name) else { return false }
        return seed.modelKey == nil
    }
}

/// Why a folder name can't be used, in plain words.
enum FolderNameProblem: Equatable {
    case empty
    case tooLong
    case taken(String)
    case inbox

    var message: String {
        switch self {
        case .empty: return Copy.folderNameEmpty
        case .tooLong: return String(format: Copy.folderNameTooLong, FolderRules.maxNameLength)
        case .taken(let name): return String(format: Copy.folderNameTaken, name)
        case .inbox: return Copy.folderNameInbox
        }
    }
}

/// Pure rules for adding, renaming, ordering and removing folders.
enum FolderRules {
    static let maxNameLength = 24
    /// Inbox included. Enough for a life, few enough for a calm chip menu.
    static let maxFolders = 12
    static let maxKeywordLength = 40
    static let maxKeywords = 60

    /// Soft, low-saturation colours. No red.
    static let palette: [String] = [
        "#7C8CE0", "#E9A86A", "#7CC9A0", "#D99AB8", "#8FB7E0", "#B79AE0",
        "#E0C56A", "#6FC2C4", "#C9A27C", "#A3B86C", "#9A9AA3"
    ]

    static let icons: [String] = [
        "folder.fill", "book.fill", "briefcase.fill", "person.3.fill", "heart.fill", "house.fill",
        "figure.run", "dumbbell.fill", "cart.fill", "paintbrush.fill", "music.note", "gamecontroller.fill",
        "leaf.fill", "airplane", "laptopcomputer", "hammer.fill", "star.fill", "sparkles"
    ]

    static func cleanName(_ raw: String) -> String {
        raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Nil when the name is fine. `renaming` is the folder's current name, so
    /// keeping the same name (or changing only its case) is allowed.
    static func problem(with raw: String, existing: [String], renaming: String? = nil) -> FolderNameProblem? {
        let name = cleanName(raw)
        if name.isEmpty { return .empty }
        if name.count > maxNameLength { return .tooLong }
        if let renaming, renaming.caseInsensitiveCompare(name) == .orderedSame { return nil }
        if name.caseInsensitiveCompare(FolderSeed.inboxName) == .orderedSame { return .inbox }
        if let clash = existing.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            return .taken(clash)
        }
        return nil
    }

    static func canAdd(count: Int) -> Bool { count < maxFolders }

    /// The model key a folder named `name` takes when it has none: the key of
    /// the default folder with that name, when no other folder uses it. So a
    /// folder named "Work" is the model's "work" folder whether it was seeded,
    /// made before keys existed, or made again after the default was removed.
    /// Nil when it already has a key, the name is not a default's, or the key
    /// is taken (a renamed default keeps it).
    static func modelKeyToGive(name: String, current: String?, takenKeys: Set<String>) -> String? {
        guard current == nil, let key = FolderSeed.defaultNamed(cleanName(name))?.modelKey,
              !takenKeys.contains(key) else { return nil }
        return key
    }

    /// "gym, Run ,yoga\nrun" → ["gym", "run", "yoga"]. Lowercased, trimmed,
    /// inner spaces kept ("case study"), duplicates and blanks dropped.
    static func parseKeywords(_ text: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for part in text.split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == ";" }) {
            let word = cleanName(String(part)).lowercased()
            guard !word.isEmpty, word.count <= maxKeywordLength, !seen.contains(word) else { continue }
            seen.insert(word)
            out.append(word)
            if out.count == maxKeywords { break }
        }
        return out
    }

    static func keywordsText(_ keywords: [String]) -> String {
        keywords.joined(separator: ", ")
    }

    /// Where a new folder goes: after the others, always before Inbox.
    static func nextSortOrder(existing: [FolderSeed]) -> Int {
        let orders = existing.filter { $0.name != FolderSeed.inboxName }.map(\.sortOrder)
        return min((orders.max() ?? -1) + 1, 98)
    }

    /// New sort orders after moving one folder up (-1) or down (+1) among the
    /// non-Inbox folders. Returns name → order for every folder that changes.
    /// Inbox never moves.
    static func reordered(_ folders: [FolderSeed], moving name: String, by step: Int) -> [String: Int] {
        var list = folders.filter { $0.name != FolderSeed.inboxName }.sorted { $0.sortOrder < $1.sortOrder }
        guard let index = list.firstIndex(where: { $0.name == name }) else { return [:] }
        let target = index + step
        guard step != 0, list.indices.contains(target) else { return [:] }
        list.swapAt(index, target)
        var changes: [String: Int] = [:]
        for (order, folder) in list.enumerated() where folder.sortOrder != order {
            changes[folder.name] = order
        }
        return changes
    }

    /// The folder name a task or habit should carry after a rename (new name)
    /// or a removal (nil = Inbox). Names that aren't the changed folder stay.
    static func reassigned(_ current: String?, from old: String, to new: String?) -> String? {
        guard let current, current.caseInsensitiveCompare(old) == .orderedSame else { return current }
        guard let new, new != FolderSeed.inboxName else { return nil }
        return new
    }

    /// Words this folder shares with other folders, so the editor can say so.
    static func sharedWords(_ keywords: [String], others: [FolderSeed]) -> [(folder: String, word: String)] {
        var out: [(folder: String, word: String)] = []
        for other in others {
            let theirs = Set(other.keywords.map { $0.lowercased() })
            for word in keywords where theirs.contains(word.lowercased()) {
                out.append((other.name, word))
            }
        }
        return out
    }

    /// Which folder a sample note would land in if this draft were saved.
    /// `replacing` is the name of the folder being edited (nil for a new one).
    /// A folder still without a name previews as "this folder".
    static func preview(_ text: String, draft: FolderSeed, replacing: String?, catalog: [FolderSeed]) -> String {
        var folders = catalog.filter { f in
            guard let replacing else { return true }
            return f.name.caseInsensitiveCompare(replacing) != .orderedSame
        }
        folders.append(FolderSeed(name: previewName(for: draft), colorHex: draft.colorHex, iconName: draft.iconName,
                                  keywords: draft.keywords, sortOrder: draft.sortOrder, modelKey: draft.modelKey))
        return TextRules.classifyFolder(text, folders: folders) ?? FolderSeed.inboxName
    }

    static func previewName(for draft: FolderSeed) -> String {
        draft.name.isEmpty ? Copy.folderThisOne : draft.name
    }

    /// "3 tasks and 1 habit" for the remove question. Nil when it's empty.
    static func contentsPhrase(tasks: Int, habits: Int) -> String? {
        var parts: [String] = []
        if tasks > 0 { parts.append(tasks == 1 ? Copy.folderOneTask : String(format: Copy.folderTasks, tasks)) }
        if habits > 0 { parts.append(habits == 1 ? Copy.folderOneHabit : String(format: Copy.folderHabits, habits)) }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " and ")
    }

    static func removeMessage(tasks: Int, habits: Int) -> String {
        guard let phrase = contentsPhrase(tasks: tasks, habits: habits) else { return Copy.folderRemoveEmpty }
        return String(format: Copy.folderRemoveMessage, phrase)
    }

    static func keywordCountText(_ count: Int) -> String {
        switch count {
        case 0: return Copy.foldersNoKeywords
        case 1: return Copy.foldersOneKeyword
        default: return String(format: Copy.foldersKeywordCount, count)
        }
    }
}
