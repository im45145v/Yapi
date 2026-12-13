import Foundation
import SwiftData

/// The one SwiftData container for the whole app: menu bar, main window,
/// capture panel (an AppKit panel outside the SwiftUI scene tree) and the
/// usage tracker all share it. Everything lives in this Mac's Application Support.
enum ModelStore {
    static let schema = Schema([
        TaskItem.self,
        Folder.self,
        Person.self,
        JournalEntry.self,
        FocusSession.self,
        UsageSample.self,
        CaptureRecord.self,
        Habit.self,
        PomodoroSession.self,
        ThoughtCheckEntry.self,
        WeeklyPlan.self
    ])

    static let shared: ModelContainer = {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            try? PersistenceController.shared.seedDefaultFolders(to: container)
            FolderStore.prepare(container: container)
            return container
        } catch {
            fatalError("Yapi could not open its local store: \(error)")
        }
    }()
}
