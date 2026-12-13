import Foundation
import SwiftData
import AppKit
import UniformTypeIdentifiers

/// Export and import of Yapi's device-move backup (see YapiBackup).
/// Everything stays on this Mac unless he saves the file somewhere synced,
/// such as a folder in iCloud Drive he picks himself.
@MainActor
enum BackupService {
    static let autoExportKey = "yapi.backup.autoExport"
    static let folderBookmarkKey = "yapi.backup.folderBookmark"
    static let lastAutoExportKey = "yapi.backup.lastAutoExport"

    static var contentType: UTType {
        UTType(filenameExtension: YapiBackup.fileExtension, conformingTo: .json) ?? .json
    }

    // MARK: - Export

    static func makeBackup(context: ModelContext, defaults: UserDefaults = .standard) throws -> YapiBackup {
        var b = YapiBackup()
        b.appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        b.exportedAt = Date()
        b.folders = try context.fetch(FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.sortOrder)])).map {
            .init(id: $0.id, name: $0.name, colorHex: $0.colorHex, iconName: $0.iconName, keywords: $0.keywords, sortOrder: $0.sortOrder, modelKey: $0.modelKey)
        }
        b.people = try context.fetch(FetchDescriptor<Person>()).map {
            .init(id: $0.id, name: $0.name, extractedFrom: $0.extractedFrom, firstMentioned: $0.firstMentioned)
        }
        b.tasks = try context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.createdAt)])).map { t in
            .init(id: t.id, title: t.title, notes: t.notes, rawInput: t.rawInput, createdAt: t.createdAt,
                  scheduledDate: t.scheduledDate, scheduledTime: t.scheduledTime, duration: t.duration,
                  durationWasStated: t.durationWasStated, completed: t.completed, remindMe: t.remindMe,
                  completedAt: t.completedAt, markedAsHard: t.markedAsHard, returnCount: t.returnCount,
                  inferredFolder: t.inferredFolder, parsedBy: t.parsedBy, userEditedFields: t.userEditedFields,
                  lastTouchedAt: t.lastTouchedAt, isResting: t.isResting, peopleIDs: t.people.map(\.id),
                  implementationIntention: t.implementationIntention, estimatedMinutes: t.estimatedMinutes,
                  actualMinutes: t.actualMinutes, estimateRecordedAt: t.estimateRecordedAt,
                  tinyNextStep: t.tinyNextStep, tinyStepMoodBefore: t.tinyStepMoodBefore,
                  tinyStepMoodAfter: t.tinyStepMoodAfter, tinyStepCompletedAt: t.tinyStepCompletedAt,
                  stuckMarkedAt: t.stuckMarkedAt)
        }
        b.habits = try context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.createdAt)])).map { h in
            .init(id: h.id, title: h.title, rawInput: h.rawInput, createdAt: h.createdAt, recurrenceJSON: h.recurrenceJSON,
                  cron: h.cron, folderName: h.folderName, remindersOn: h.remindersOn, isPaused: h.isPaused,
                  doneDays: days(h.doneDaysRaw), skippedDays: days(h.skippedDaysRaw), anchorBehavior: h.anchorBehavior)
        }
        b.journal = try context.fetch(FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.timestamp)])).map {
            .init(id: $0.id, timestamp: $0.timestamp, text: $0.text, audioFileName: $0.audioFileName,
                  duration: $0.duration, transcribedOnDevice: $0.transcribedOnDevice)
        }
        b.focusSessions = try context.fetch(FetchDescriptor<FocusSession>(sortBy: [SortDescriptor(\.startTime)])).map {
            .init(id: $0.id, taskID: $0.task?.id, startTime: $0.startTime, endTime: $0.endTime,
                  plannedDuration: $0.plannedDuration, actualDuration: $0.actualDuration, intent: $0.intent,
                  completed: $0.completed, endedEarly: $0.endedEarly)
        }
        b.captures = try context.fetch(FetchDescriptor<CaptureRecord>(sortBy: [SortDescriptor(\.createdAt)])).map {
            .init(id: $0.id, createdAt: $0.createdAt, heardText: $0.heardText, text: $0.text, spoken: $0.spoken,
                  languageCode: $0.languageCode, taskIDs: $0.taskIDs)
        }
        b.pomodoroSessions = try context.fetch(FetchDescriptor<PomodoroSession>(sortBy: [SortDescriptor(\.startedAt)])).map {
            .init(id: $0.id, startedAt: $0.startedAt, endedAt: $0.endedAt, plannedDuration: $0.plannedDuration,
                  actualDuration: $0.actualDuration, keptGoing: $0.keptGoing, completedFullDuration: $0.completedFullDuration,
                  taskTitle: $0.taskTitle, intention: $0.intention, checkIn: $0.checkIn)
        }
        b.thoughtChecks = try context.fetch(FetchDescriptor<ThoughtCheckEntry>(sortBy: [SortDescriptor(\.createdAt)])).map {
            .init(id: $0.id, createdAt: $0.createdAt, aboutWhat: $0.aboutWhat, worry: $0.worry,
                  kinderThought: $0.kinderThought, smallestStep: $0.smallestStep)
        }
        b.weeklyPlans = try context.fetch(FetchDescriptor<WeeklyPlan>(sortBy: [SortDescriptor(\.weekStartDate)])).map {
            .init(id: $0.id, weekStartDate: $0.weekStartDate, createdAt: $0.createdAt,
                  intentions: $0.intentions, lastWeekReflection: $0.lastWeekReflection)
        }
        b.settings = YapiBackup.exportableSettings(from: defaults.dictionaryRepresentation())
        return b
    }

    static func write(_ backup: YapiBackup, to url: URL) throws {
        try backup.encoded().write(to: url, options: .atomic)
    }

    static func read(from url: URL) throws -> YapiBackup {
        try YapiBackup.decode(Data(contentsOf: url))
    }

    // MARK: - Import

    enum Mode { case merge, replace }

    struct Preview {
        let url: URL
        let backup: YapiBackup
        let plan: YapiBackup.MergePlan
    }

    static func preview(url: URL, context: ModelContext) throws -> Preview {
        let backup = try read(from: url)
        let tasks = Set(try context.fetch(FetchDescriptor<TaskItem>()).map(\.id))
        let habits = Set(try context.fetch(FetchDescriptor<Habit>()).map(\.id))
        let journal = Set(try context.fetch(FetchDescriptor<JournalEntry>()).map(\.id))
        let folders = Set(try context.fetch(FetchDescriptor<Folder>()).map { $0.name.lowercased() })
        let plan = backup.mergePlan(existingTaskIDs: tasks, existingHabitIDs: habits, existingJournalIDs: journal, existingFolderNames: folders)
        return Preview(url: url, backup: backup, plan: plan)
    }

    /// Restores a backup. Replace first saves a full backup of what is on this
    /// Mac now (to Application Support/Yapi/Backups) and returns its URL.
    @discardableResult
    static func apply(_ backup: YapiBackup, mode: Mode, context: ModelContext, defaults: UserDefaults = .standard) throws -> URL? {
        var safetyCopy: URL?
        if mode == .replace {
            safetyCopy = try saveSafetyCopy(context: context)
            for t in try context.fetch(FetchDescriptor<TaskItem>()) { NotificationService.shared.cancelReminders(for: t) }
            // Let go of a running focus session before every session is
            // deleted, so the menu bar never reads a deleted one.
            FocusSessions.releaseActive()
            try context.delete(model: FocusSession.self)
            try context.delete(model: CaptureRecord.self)
            try context.delete(model: PomodoroSession.self)
            try context.delete(model: ThoughtCheckEntry.self)
            try context.delete(model: WeeklyPlan.self)
            try context.delete(model: TaskItem.self)
            try context.delete(model: Person.self)
            try context.delete(model: Habit.self)
            try context.delete(model: JournalEntry.self)
            try context.delete(model: Folder.self)
            try context.save()
        }

        // Folders (by name)
        let existingFolders = try context.fetch(FetchDescriptor<Folder>())
        var folderNames = Set(existingFolders.map { $0.name.lowercased() })
        // A default folder renamed on one Mac keeps its model key; never give
        // two folders the same key.
        var modelKeys = Set(existingFolders.compactMap(\.modelKey))
        for f in backup.folders where !folderNames.contains(f.name.lowercased()) {
            let key = f.modelKey.flatMap { modelKeys.contains($0) ? nil : $0 }
            let folder = Folder(name: f.name, colorHex: f.colorHex, iconName: f.iconName, keywords: f.keywords, sortOrder: f.sortOrder, modelKey: key)
            folder.id = f.id
            context.insert(folder)
            folderNames.insert(f.name.lowercased())
            if let key { modelKeys.insert(key) }
        }

        // People
        var peopleByID: [UUID: Person] = [:]
        for p in try context.fetch(FetchDescriptor<Person>()) { peopleByID[p.id] = p }
        for p in backup.people where peopleByID[p.id] == nil {
            let person = Person(name: p.name, extractedFrom: p.extractedFrom)
            person.id = p.id
            person.firstMentioned = p.firstMentioned
            context.insert(person)
            peopleByID[p.id] = person
        }

        // Tasks
        var tasksByID: [UUID: TaskItem] = [:]
        for t in try context.fetch(FetchDescriptor<TaskItem>()) { tasksByID[t.id] = t }
        for d in backup.tasks where tasksByID[d.id] == nil {
            let t = TaskItem(title: d.title)
            t.id = d.id
            t.notes = d.notes
            t.rawInput = d.rawInput
            t.createdAt = d.createdAt
            t.scheduledDate = d.scheduledDate
            t.scheduledTime = d.scheduledTime
            t.duration = d.duration
            t.durationWasStated = d.durationWasStated
            t.completed = d.completed
            t.remindMe = d.remindMe
            t.completedAt = d.completedAt
            t.markedAsHard = d.markedAsHard
            t.returnCount = d.returnCount
            t.inferredFolder = d.inferredFolder
            t.parsedBy = d.parsedBy
            t.userEditedFields = d.userEditedFields
            t.lastTouchedAt = d.lastTouchedAt
            t.isResting = d.isResting
            t.implementationIntention = d.implementationIntention
            t.estimatedMinutes = d.estimatedMinutes
            t.actualMinutes = d.actualMinutes
            t.estimateRecordedAt = d.estimateRecordedAt
            t.tinyNextStep = d.tinyNextStep
            t.tinyStepMoodBefore = d.tinyStepMoodBefore
            t.tinyStepMoodAfter = d.tinyStepMoodAfter
            t.tinyStepCompletedAt = d.tinyStepCompletedAt
            t.stuckMarkedAt = d.stuckMarkedAt
            context.insert(t)
            t.people = d.peopleIDs.compactMap { peopleByID[$0] }
            tasksByID[d.id] = t
            if t.remindMe, !t.completed { NotificationService.shared.scheduleReminders(for: t) }
        }

        // Habits (existing ones get the union of check-ins)
        var habitsByID: [UUID: Habit] = [:]
        for h in try context.fetch(FetchDescriptor<Habit>()) { habitsByID[h.id] = h }
        for d in backup.habits {
            if let existing = habitsByID[d.id] {
                existing.doneDaysRaw = YapiBackup.mergedDays(days(existing.doneDaysRaw), d.doneDays).suffix(400).joined(separator: ",")
                existing.skippedDaysRaw = YapiBackup.mergedDays(days(existing.skippedDaysRaw), d.skippedDays).suffix(400).joined(separator: ",")
                continue
            }
            let h = Habit(title: d.title, rawInput: d.rawInput, recurrence: Recurrence(), folderName: d.folderName)
            h.id = d.id
            h.createdAt = d.createdAt
            h.recurrenceJSON = d.recurrenceJSON
            h.cron = d.cron
            h.remindersOn = d.remindersOn
            h.isPaused = d.isPaused
            h.doneDaysRaw = d.doneDays.joined(separator: ",")
            h.skippedDaysRaw = d.skippedDays.joined(separator: ",")
            h.anchorBehavior = d.anchorBehavior
            context.insert(h)
        }

        // Journal
        let journalIDs = Set(try context.fetch(FetchDescriptor<JournalEntry>()).map(\.id))
        for d in backup.journal where !journalIDs.contains(d.id) {
            let e = JournalEntry(text: d.text, audioFileName: d.audioFileName, duration: d.duration, transcribedOnDevice: d.transcribedOnDevice)
            e.id = d.id
            e.timestamp = d.timestamp
            context.insert(e)
        }

        // Focus sessions
        let focusIDs = Set(try context.fetch(FetchDescriptor<FocusSession>()).map(\.id))
        for d in backup.focusSessions where !focusIDs.contains(d.id) {
            let f = FocusSession(task: d.taskID.flatMap { tasksByID[$0] }, intent: d.intent, plannedDuration: d.plannedDuration)
            f.id = d.id
            f.startTime = d.startTime
            f.endTime = d.endTime
            f.actualDuration = d.actualDuration
            f.completed = d.completed
            f.endedEarly = d.endedEarly
            context.insert(f)
        }

        // Capture history
        let captureIDs = Set(try context.fetch(FetchDescriptor<CaptureRecord>()).map(\.id))
        for d in backup.captures where !captureIDs.contains(d.id) {
            let c = CaptureRecord(heardText: d.heardText, text: d.text, spoken: d.spoken, languageCode: d.languageCode, taskIDs: d.taskIDs)
            c.id = d.id
            c.createdAt = d.createdAt
            context.insert(c)
        }
        
        // Pomodoro sessions
        let pomodoroIDs = Set(try context.fetch(FetchDescriptor<PomodoroSession>()).map(\.id))
        for d in backup.pomodoroSessions where !pomodoroIDs.contains(d.id) {
            let p = PomodoroSession(plannedDuration: d.plannedDuration, taskTitle: d.taskTitle)
            p.id = d.id
            p.startedAt = d.startedAt
            p.endedAt = d.endedAt
            p.actualDuration = d.actualDuration
            p.keptGoing = d.keptGoing
            p.completedFullDuration = d.completedFullDuration
            p.intention = d.intention
            p.checkIn = d.checkIn
            context.insert(p)
        }
        
        // Thought checks
        let thoughtCheckIDs = Set(try context.fetch(FetchDescriptor<ThoughtCheckEntry>()).map(\.id))
        for d in backup.thoughtChecks where !thoughtCheckIDs.contains(d.id) {
            let t = ThoughtCheckEntry(aboutWhat: d.aboutWhat, worry: d.worry, kinderThought: d.kinderThought, smallestStep: d.smallestStep)
            t.id = d.id
            t.createdAt = d.createdAt
            context.insert(t)
        }
        
        // Weekly plans
        let weeklyPlanIDs = Set(try context.fetch(FetchDescriptor<WeeklyPlan>()).map(\.id))
        for d in backup.weeklyPlans where !weeklyPlanIDs.contains(d.id) {
            let w = WeeklyPlan(weekStartDate: d.weekStartDate, intentions: d.intentions)
            w.id = d.id
            w.createdAt = d.createdAt
            w.lastWeekReflection = d.lastWeekReflection
            context.insert(w)
        }

        // Settings: only plain, non-secret keys (filtered again on the way in).
        // Merge keeps this Mac's settings; replace takes the backup's.
        if mode == .replace {
            for (key, value) in backup.settings where YapiBackup.isExportableSetting(key) {
                defaults.set(value.plistValue, forKey: key)
            }
        }

        try context.save()
        FolderStore.prepare(container: context.container)
        HabitReminderScheduler.shared.refresh()
        // A restored app-cue toggle takes effect now, not at next launch.
        CueWatcher.shared.syncWithSetting()
        return safetyCopy
    }

    /// A full JSON backup of the current store, saved before a replace.
    static func saveSafetyCopy(context: ModelContext) throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Yapi/Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = dir.appendingPathComponent("Before-Import-\(f.string(from: Date())).\(YapiBackup.fileExtension)")
        try write(try makeBackup(context: context), to: url)
        return url
    }

    // MARK: - Auto export (daily, to a folder he picked)

    static var autoExportFolderName: String? {
        guard let url = resolveFolder() else { return nil }
        return url.lastPathComponent
    }

    static func rememberFolder(_ url: URL) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: folderBookmarkKey)
    }

    static func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: folderBookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale { try? rememberFolder(url) }
        return url
    }

    static var lastAutoExport: Date? {
        UserDefaults.standard.object(forKey: lastAutoExportKey) as? Date
    }

    /// Called on launch and from a timer. Writes at most one file per day.
    /// Same-day runs overwrite that day's file. Never deletes older files.
    static func autoExportIfDue(context: ModelContext, now: Date = Date()) {
        guard UserDefaults.standard.bool(forKey: autoExportKey) else { return }
        if let last = lastAutoExport, Calendar.current.isDate(last, inSameDayAs: now) { return }
        _ = exportToChosenFolder(context: context, now: now)
    }

    @discardableResult
    static func exportToChosenFolder(context: ModelContext, now: Date = Date()) -> Bool {
        guard let folder = resolveFolder() else { return false }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        do {
            let url = folder.appendingPathComponent(YapiBackup.fileName(for: now))
            try write(try makeBackup(context: context), to: url)
            UserDefaults.standard.set(now, forKey: lastAutoExportKey)
            ylog("auto backup written (\(url.lastPathComponent))")
            return true
        } catch {
            ylog("auto backup failed: \(error.localizedDescription)")
            return false
        }
    }

    private static func days(_ raw: String) -> [String] {
        raw.split(separator: ",").map(String.init)
    }
}
