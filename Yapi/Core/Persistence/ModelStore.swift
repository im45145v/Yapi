import Foundation
import SwiftData

/// The one SwiftData container for the whole app: menu bar, main window,
/// capture panel (an AppKit panel outside the SwiftUI scene tree) and the
/// usage tracker all share it. Everything lives in this Mac's Application Support.
///
/// Opening it can fail (a damaged or unreadable file). Then nothing is
/// deleted, moved, reset or replaced, and there is no in-memory stand-in he
/// could type tasks into and lose: `loadResult` holds the error, YapiApp and
/// AppDelegate check `container` first, and the app only shows
/// `StoreProblemAlert` and quits.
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

    /// Where the store lives. Building it opens nothing.
    static let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

    /// Why the store could not be opened, as text (kept simple and Sendable).
    struct LoadFailure {
        let storeURL: URL
        let localizedDescription: String
        let debugDescription: String
    }

    enum LoadResult {
        case loaded(ModelContainer)
        case failed(LoadFailure)
    }

    /// Opened once, on first use. On failure nothing else is tried.
    static let loadResult: LoadResult = {
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            try? PersistenceController.shared.seedDefaultFolders(to: container)
            FolderStore.prepare(container: container)
            return .loaded(container)
        } catch {
            ylog("Yapi: could not open the local store at \(configuration.url.path): \(error)")
            return .failed(LoadFailure(
                storeURL: configuration.url,
                localizedDescription: error.localizedDescription,
                debugDescription: String(describing: error)
            ))
        }
    }()

    /// The container, or nil when the store could not be opened.
    static var container: ModelContainer? {
        if case .loaded(let container) = loadResult { return container }
        return nil
    }

    /// The error, or nil when the store opened.
    static var failure: LoadFailure? {
        if case .failed(let failure) = loadResult { return failure }
        return nil
    }

    /// The container for code that only runs once the store opened. Every
    /// way in (scenes, AppDelegate launch, hotkey, yapi:// links, the capture
    /// panel) checks `container` first, so this guard is never reached on
    /// the failure path. If it ever is, it stops rather than write anywhere.
    static var shared: ModelContainer {
        guard let container else {
            fatalError("ModelStore.shared was used although the store could not be opened. Check ModelStore.container first.")
        }
        return container
    }
}
