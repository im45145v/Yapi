import Foundation
import SwiftData

final class PersistenceController {
    static let shared = PersistenceController()

    // MARK: - Export

    /// Writes everything to a JSON file the person can keep. Returns its URL.
    func exportAllData(from container: ModelContainer) throws -> URL {
        let context = ModelContext(container)
        let iso = ISO8601DateFormatter()

        var export: [String: Any] = [
            "exportDate": iso.string(from: Date()),
            "app": "Yapi",
            "version": "2"
        ]
        export["tasks"] = try context.fetch(FetchDescriptor<TaskItem>()).map { taskToDict($0, iso) }
        export["folders"] = try context.fetch(FetchDescriptor<Folder>()).map(folderToDict)
        export["journalEntries"] = try context.fetch(FetchDescriptor<JournalEntry>()).map { journalToDict($0, iso) }
        export["focusSessions"] = try context.fetch(FetchDescriptor<FocusSession>()).map { sessionToDict($0, iso) }
        export["usageSamples"] = try context.fetch(FetchDescriptor<UsageSample>()).map { usageToDict($0, iso) }
        export["habits"] = try context.fetch(FetchDescriptor<Habit>()).map { habit -> [String: Any] in
            [
                "title": habit.title,
                "rawInput": habit.rawInput,
                "createdAt": iso.string(from: habit.createdAt),
                "schedule": habit.schedule,
                "cron": habit.cron,
                "recurrence": habit.recurrenceJSON,
                "remindersOn": habit.remindersOn,
                "doneDays": habit.doneDaysRaw,
                "anchor": habit.anchorBehavior
            ]
        }
        export["captures"] = try context.fetch(FetchDescriptor<CaptureRecord>()).map { record -> [String: Any] in
            [
                "createdAt": iso.string(from: record.createdAt),
                "heardText": record.heardText,
                "text": record.text,
                "spoken": record.spoken,
                "language": record.languageCode,
                "taskCount": record.taskCount
            ]
        }
        export["spellingCorrections"] = SpellingCorrections.load().map { ["heard": $0.heard, "written": $0.written] }
        export["pomodoroSessions"] = try context.fetch(FetchDescriptor<PomodoroSession>()).map { session -> [String: Any] in
            var dict: [String: Any] = [
                "startedAt": iso.string(from: session.startedAt),
                "plannedMinutes": session.plannedDuration / 60,
                "actualMinutes": session.actualDuration / 60,
                "keptGoing": session.keptGoing,
                "completedFull": session.completedFullDuration
            ]
            if let ended = session.endedAt { dict["endedAt"] = iso.string(from: ended) }
            if !session.taskTitle.isEmpty { dict["task"] = session.taskTitle }
            return dict
        }
        export["thoughtChecks"] = try context.fetch(FetchDescriptor<ThoughtCheckEntry>()).map { entry -> [String: Any] in
            [
                "createdAt": iso.string(from: entry.createdAt),
                "about": entry.aboutWhat,
                "worry": entry.worry,
                "kinder": entry.kinderThought,
                "smallestStep": entry.smallestStep
            ]
        }
        export["weeklyPlans"] = try context.fetch(FetchDescriptor<WeeklyPlan>()).map { plan -> [String: Any] in
            [
                "weekStart": iso.string(from: plan.weekStartDate),
                "createdAt": iso.string(from: plan.createdAt),
                "intentions": plan.intentions,
                "reflection": plan.lastWeekReflection
            ]
        }

        let json = try JSONSerialization.data(withJSONObject: export, options: [.prettyPrinted, .sortedKeys])
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmm"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Yapi-Export-\(stamp.string(from: Date())).json")
        try json.write(to: url)
        return url
    }

    // MARK: - Delete all

    /// Deletes every task, person, journal entry (and its audio), focus session
    /// and usage sample, the learned folder words and the pet's tally, then
    /// puts the default folders back.
    func deleteAllData(from container: ModelContainer) throws {
        let context = ModelContext(container)
        // Object-by-object for models with relationships (batch delete can trip
        // over relationship inverses); batch delete for the flat ones.
        try context.fetch(FetchDescriptor<FocusSession>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<TaskItem>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Person>()).forEach { context.delete($0) }
        try context.save()
        try context.delete(model: JournalEntry.self)
        try context.delete(model: UsageSample.self)
        try context.delete(model: CaptureRecord.self)
        try context.delete(model: Habit.self)
        try context.delete(model: PomodoroSession.self)
        try context.delete(model: ThoughtCheckEntry.self)
        try context.delete(model: WeeklyPlan.self)
        try context.delete(model: Folder.self)
        try context.save()
        JournalStorage.deleteAllAudio()
        FolderLearning.forget() // words learned from task titles go with the tasks
        // The pet's tally counts these tasks and returns, so it goes too
        // (an explicit wipe, not decay).
        CompanionStore.forgetAll()
        CompanionService.shared.forgetAll()
        try seedDefaultFolders(to: container)
        FolderStore.prepare(container: container)
    }

    // MARK: - Seed

    func seedDefaultFolders(to container: ModelContainer) throws {
        let context = ModelContext(container)
        let existing = try context.fetchCount(FetchDescriptor<Folder>())
        guard existing == 0 else { return }
        for folder in Folder.makeDefaults() {
            context.insert(folder)
        }
        try context.save()
    }

    // MARK: - Helpers

    private func taskToDict(_ task: TaskItem, _ iso: ISO8601DateFormatter) -> [String: Any] {
        var dict: [String: Any] = [
            "id": task.id.uuidString,
            "title": task.title,
            "rawInput": task.rawInput,
            "notes": task.notes,
            "createdAt": iso.string(from: task.createdAt),
            "durationMinutes": Int(task.duration / 60),
            "completed": task.completed,
            "markedAsHard": task.markedAsHard,
            "returnCount": task.returnCount,
            "resting": task.isResting,
            "people": task.people.map(\.name),
            "parsedBy": task.parsedBy
        ]
        if let folder = task.inferredFolder { dict["folder"] = folder }
        if let d = task.scheduledDate { dict["scheduledDate"] = iso.string(from: d) }
        if let t = task.scheduledTime { dict["scheduledTime"] = iso.string(from: t) }
        if let c = task.completedAt { dict["completedAt"] = iso.string(from: c) }
        if !task.implementationIntention.isEmpty { dict["when"] = task.implementationIntention }
        if task.estimatedMinutes > 0 { dict["estimatedMinutes"] = task.estimatedMinutes }
        if task.actualMinutes > 0 { dict["actualMinutes"] = task.actualMinutes }
        if !task.tinyNextStep.isEmpty { dict["tinyStep"] = task.tinyNextStep }
        return dict
    }

    private func folderToDict(_ folder: Folder) -> [String: Any] {
        [
            "id": folder.id.uuidString,
            "name": folder.name,
            "colorHex": folder.colorHex,
            "iconName": folder.iconName,
            "keywords": folder.keywords
        ]
    }

    private func journalToDict(_ entry: JournalEntry, _ iso: ISO8601DateFormatter) -> [String: Any] {
        var dict: [String: Any] = [
            "id": entry.id.uuidString,
            "timestamp": iso.string(from: entry.timestamp),
            "text": entry.text,
            "durationSeconds": Int(entry.duration)
        ]
        if let name = entry.audioFileName { dict["audioFile"] = name }
        return dict
    }

    private func sessionToDict(_ session: FocusSession, _ iso: ISO8601DateFormatter) -> [String: Any] {
        var dict: [String: Any] = [
            "id": session.id.uuidString,
            "startTime": iso.string(from: session.startTime),
            "intent": session.intent,
            "plannedMinutes": Int(session.plannedDuration / 60),
            "actualMinutes": Int(session.actualDuration / 60),
            "completed": session.completed
        ]
        if let end = session.endTime { dict["endTime"] = iso.string(from: end) }
        if let title = session.task?.title { dict["task"] = title }
        return dict
    }

    private func usageToDict(_ sample: UsageSample, _ iso: ISO8601DateFormatter) -> [String: Any] {
        [
            "start": iso.string(from: sample.timestamp),
            "app": sample.appName,
            "bundleID": sample.bundleIdentifier,
            "seconds": Int(sample.durationSeconds)
        ]
    }
}
