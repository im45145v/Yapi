import Foundation
import SwiftData

/// Adds, edits, orders and removes folders in the store, keeps every task and
/// habit pointing at the right folder name, and refreshes `FolderCatalog` so
/// capture sorts into the folders as they are now.
///
/// Removing a folder never deletes anything: its tasks and habits move to Inbox.
enum FolderStore {
    enum StoreError: LocalizedError {
        case name(FolderNameProblem)
        case tooMany
        case inbox

        var errorDescription: String? {
            switch self {
            case .name(let problem): return problem.message
            case .tooMany: return Copy.foldersLimit
            case .inbox: return Copy.folderNameInbox
            }
        }
    }

    /// Launch (and after a backup import): give folders named like a default
    /// the default's model key when it is free (stores and backups made before
    /// keys existed), then load the catalog. What he taught a folder under its
    /// name ("n:work") moves to its new key ("m:work"), so it isn't lost.
    static func prepare(container: ModelContainer) {
        let context = ModelContext(container)
        if let folders = try? context.fetch(FetchDescriptor<Folder>()) {
            var taken = Set(folders.compactMap(\.modelKey))
            var moves: [(from: String, to: String)] = []
            for folder in folders where folder.modelKey == nil {
                if let key = FolderRules.modelKeyToGive(name: folder.name, current: nil, takenKeys: taken) {
                    let oldKey = FolderLearning.key(for: folder.seed)
                    folder.modelKey = key
                    taken.insert(key)
                    moves.append((from: oldKey, to: FolderLearning.key(for: folder.seed)))
                }
            }
            if !moves.isEmpty {
                try? context.save()
                for move in moves { FolderLearning.folderRenamed(from: move.from, to: move.to) }
            }
        }
        refreshCatalog(context: context)
    }

    static func refreshCatalog(context: ModelContext) {
        let folders = (try? context.fetch(FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        FolderCatalog.set(folders.map(\.seed))
    }

    static func allFolders(context: ModelContext) -> [Folder] {
        (try? context.fetch(FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
    }

    /// How many tasks and habits carry this folder name.
    static func contents(of name: String, context: ModelContext) -> (tasks: Int, habits: Int) {
        let tasks = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? [])
            .filter { ($0.inferredFolder ?? "").caseInsensitiveCompare(name) == .orderedSame }.count
        let habits = ((try? context.fetch(FetchDescriptor<Habit>())) ?? [])
            .filter { ($0.folderName ?? "").caseInsensitiveCompare(name) == .orderedSame }.count
        return (tasks, habits)
    }

    @discardableResult
    static func add(name rawName: String, colorHex: String, iconName: String, keywords: [String], context: ModelContext) throws -> Folder {
        let existing = allFolders(context: context)
        guard FolderRules.canAdd(count: existing.count) else { throw StoreError.tooMany }
        if let problem = FolderRules.problem(with: rawName, existing: existing.map(\.name)) {
            throw StoreError.name(problem)
        }
        let name = FolderRules.cleanName(rawName)
        // Made again after the default was removed: the same key now, not
        // only after the next launch (see prepare).
        let key = FolderRules.modelKeyToGive(name: name, current: nil, takenKeys: Set(existing.compactMap(\.modelKey)))
        let folder = Folder(name: name, colorHex: colorHex, iconName: iconName,
                            keywords: keywords, sortOrder: FolderRules.nextSortOrder(existing: existing.map(\.seed)),
                            modelKey: key)
        context.insert(folder)
        try context.save()
        refreshCatalog(context: context)
        return folder
    }

    /// Saves edits. A new name is carried over to every task and habit that
    /// had the old one. Inbox keeps its name and has no words.
    static func update(_ folder: Folder, name rawName: String, colorHex: String, iconName: String, keywords: [String], context: ModelContext) throws {
        let oldName = folder.name
        let oldLearningKey = FolderLearning.key(for: folder.seed)
        var newName = oldName
        var otherKeys = Set<String>()
        if !folder.isInbox {
            let others = allFolders(context: context).filter { $0.id != folder.id }
            if let problem = FolderRules.problem(with: rawName, existing: others.map(\.name), renaming: oldName) {
                throw StoreError.name(problem)
            }
            newName = FolderRules.cleanName(rawName)
            otherKeys = Set(others.compactMap(\.modelKey))
        }
        folder.name = newName
        folder.colorHex = colorHex
        folder.iconName = iconName
        folder.keywords = folder.isInbox ? [] : keywords
        // Renamed to a default's name whose key is free: that key now, as
        // prepare would give it at the next launch.
        if !folder.isInbox, let key = FolderRules.modelKeyToGive(name: newName, current: folder.modelKey, takenKeys: otherKeys) {
            folder.modelKey = key
        }
        if newName != oldName {
            reassign(from: oldName, to: newName, context: context)
        }
        // His own folders are keyed by name: what they learned follows.
        let newLearningKey = FolderLearning.key(for: folder.seed)
        if newLearningKey != oldLearningKey {
            FolderLearning.folderRenamed(from: oldLearningKey, to: newLearningKey)
        }
        try context.save()
        refreshCatalog(context: context)
    }

    /// Removes the folder. Its tasks and habits move to Inbox; nothing else
    /// changes. Inbox itself can't be removed.
    static func remove(_ folder: Folder, context: ModelContext) throws {
        guard !folder.isInbox else { throw StoreError.inbox }
        let name = folder.name
        let learningKey = FolderLearning.key(for: folder.seed)
        reassign(from: name, to: nil, context: context)
        context.delete(folder)
        try context.save()
        FolderLearning.folderRemoved(key: learningKey)
        refreshCatalog(context: context)
    }

    /// Moves a folder one place up (-1) or down (+1). Inbox stays last.
    static func move(_ folder: Folder, by step: Int, context: ModelContext) throws {
        let folders = allFolders(context: context)
        let changes = FolderRules.reordered(folders.map(\.seed), moving: folder.name, by: step)
        guard !changes.isEmpty else { return }
        for f in folders {
            if let order = changes[f.name] { f.sortOrder = order }
        }
        try context.save()
        refreshCatalog(context: context)
    }

    private static func reassign(from old: String, to new: String?, context: ModelContext) {
        for task in (try? context.fetch(FetchDescriptor<TaskItem>())) ?? [] {
            let next = FolderRules.reassigned(task.inferredFolder, from: old, to: new)
            if next != task.inferredFolder { task.inferredFolder = next }
        }
        for habit in (try? context.fetch(FetchDescriptor<Habit>())) ?? [] {
            let next = FolderRules.reassigned(habit.folderName, from: old, to: new)
            if next != habit.folderName { habit.folderName = next }
        }
    }
}
