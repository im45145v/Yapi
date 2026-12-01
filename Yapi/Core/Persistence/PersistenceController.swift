import Foundation
import SwiftData

class PersistenceController {
    static let shared = PersistenceController()
    
    // MARK: - Export Data
    
    func exportAllData(from container: ModelContainer) throws -> URL {
        let context = ModelContext(container)
        
        var exportData: [String: Any] = [:]
        exportData["exportDate"] = ISO8601DateFormatter().string(from: Date())
        exportData["version"] = "1.0"
        
        // Export tasks
        let taskDescriptor = FetchDescriptor<Task>()
        let tasks = try context.fetch(taskDescriptor)
        exportData["tasks"] = tasks.map { taskToDict($0) }
        
        // Export folders
        let folderDescriptor = FetchDescriptor<Folder>()
        let folders = try context.fetch(folderDescriptor)
        exportData["folders"] = folders.map { folderToDict($0) }
        
        // Export journal entries
        let journalDescriptor = FetchDescriptor<JournalEntry>()
        let journalEntries = try context.fetch(journalDescriptor)
        exportData["journalEntries"] = journalEntries.map { journalToDict($0) }
        
        // Export focus sessions
        let sessionDescriptor = FetchDescriptor<FocusSession>()
        let sessions = try context.fetch(sessionDescriptor)
        exportData["focusSessions"] = sessions.map { sessionToDict($0) }
        
        // Create JSON file
        let jsonData = try JSONSerialization.data(withJSONObject: exportData, options: .prettyPrinted)
        
        let fileName = "Yapi-Export-\(Date().timeIntervalSince1970).json"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try jsonData.write(to: tempURL)
        
        return tempURL
    }
    
    // MARK: - Delete All Data
    
    func deleteAllData(from container: ModelContainer) throws {
        let context = ModelContext(container)
        
        // Delete all tasks
        try context.delete(model: Task.self)
        
        // Delete all folders
        try context.delete(model: Folder.self)
        
        // Delete all people
        try context.delete(model: Person.self)
        
        // Delete all journal entries
        try context.delete(model: JournalEntry.self)
        
        // Delete all focus sessions
        try context.delete(model: FocusSession.self)
        
        // Delete all usage samples
        try context.delete(model: UsageSample.self)
        
        try context.save()
    }
    
    // MARK: - Seed Default Data
    
    func seedDefaultFolders(to container: ModelContainer) throws {
        let context = ModelContext(container)
        
        // Check if folders already exist
        let descriptor = FetchDescriptor<Folder>()
        let existing = try context.fetch(descriptor)
        
        guard existing.isEmpty else { return }
        
        // Add default folders
        for folder in Folder.defaultFolders {
            context.insert(folder)
        }
        
        try context.save()
    }
    
    // MARK: - Helper Methods
    
    private func taskToDict(_ task: Task) -> [String: Any] {
        var dict: [String: Any] = [
            "id": task.id.uuidString,
            "title": task.title,
            "notes": task.notes,
            "createdAt": ISO8601DateFormatter().string(from: task.createdAt),
            "completed": task.completed,
            "markedAsHard": task.markedAsHard,
            "returnCount": task.returnCount
        ]
        
        if let scheduledDate = task.scheduledDate {
            dict["scheduledDate"] = ISO8601DateFormatter().string(from: scheduledDate)
        }
        
        return dict
    }
    
    private func folderToDict(_ folder: Folder) -> [String: Any] {
        return [
            "id": folder.id.uuidString,
            "name": folder.name,
            "colorHex": folder.colorHex,
            "iconName": folder.iconName,
            "keywords": folder.keywords
        ]
    }
    
    private func journalToDict(_ entry: JournalEntry) -> [String: Any] {
        var dict: [String: Any] = [
            "id": entry.id.uuidString,
            "timestamp": ISO8601DateFormatter().string(from: entry.timestamp),
            "text": entry.text
        ]
        
        if let audioURL = entry.audioFileURL {
            dict["audioFileURL"] = audioURL
        }
        
        return dict
    }
    
    private func sessionToDict(_ session: FocusSession) -> [String: Any] {
        var dict: [String: Any] = [
            "id": session.id.uuidString,
            "startTime": ISO8601DateFormatter().string(from: session.startTime),
            "intent": session.intent,
            "plannedDuration": session.plannedDuration,
            "actualDuration": session.actualDuration,
            "completed": session.completed
        ]
        
        if let endTime = session.endTime {
            dict["endTime"] = ISO8601DateFormatter().string(from: endTime)
        }
        
        return dict
    }
}
