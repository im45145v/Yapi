import Foundation

/// Yapi's device-move backup: one human-readable JSON file
/// ("Yapi-Backup-2026-12-03.yapibackup"). Pure Foundation so it can be
/// round-trip checked anywhere.
///
/// Holds tasks, people, habits with their check-ins, journal text, focus
/// sessions, capture history, folders and plain settings. Never holds the
/// Composio key (that lives only in the Keychain) or anything secret, and no
/// per-Mac data such as folder bookmarks or Composio account ids.
/// Journal audio files are not inside the JSON; only their file names are.
struct YapiBackup: Codable, Equatable {
    static let currentSchemaVersion = 2  // Bumped for evidence-informed methods
    static let fileExtension = "yapibackup"

    var schemaVersion: Int = YapiBackup.currentSchemaVersion
    var app: String = "Yapi"
    var appVersion: String = ""
    var exportedAt: Date = Date()
    
    var folders: [FolderDTO] = []
    var people: [PersonDTO] = []
    var tasks: [TaskDTO] = []
    var habits: [HabitDTO] = []
    var journal: [JournalDTO] = []
    var focusSessions: [FocusDTO] = []
    var captures: [CaptureDTO] = []
    var pomodoroSessions: [PomodoroDTO] = []
    var thoughtChecks: [ThoughtCheckDTO] = []
    var weeklyPlans: [WeeklyPlanDTO] = []
    var settings: [String: SettingValue] = [:]

    struct FolderDTO: Codable, Equatable {
        var id: UUID
        var name: String
        var colorHex: String
        var iconName: String
        var keywords: [String]
        var sortOrder: Int
    }

    struct PersonDTO: Codable, Equatable {
        var id: UUID
        var name: String
        var extractedFrom: String
        var firstMentioned: Date
    }

    struct TaskDTO: Codable, Equatable {
        var id: UUID
        var title: String
        var notes: String
        var rawInput: String
        var createdAt: Date
        var scheduledDate: Date?
        var scheduledTime: Date?
        var duration: TimeInterval
        var durationWasStated: Bool
        var completed: Bool
        var remindMe: Bool
        var completedAt: Date?
        var markedAsHard: Bool
        var returnCount: Int
        var inferredFolder: String?
        var parsedBy: String
        var userEditedFields: Bool
        var lastTouchedAt: Date
        var isResting: Bool
        var peopleIDs: [UUID]
        var implementationIntention: String
        var estimatedMinutes: Int
        var actualMinutes: Int
        var estimateRecordedAt: Date?
        var tinyNextStep: String
        var tinyStepMoodBefore: Int
        var tinyStepMoodAfter: Int
        var tinyStepCompletedAt: Date?
        var stuckMarkedAt: Date?
    }

    struct HabitDTO: Codable, Equatable {
        var id: UUID
        var title: String
        var rawInput: String
        var createdAt: Date
        var recurrenceJSON: String
        var cron: String
        var folderName: String?
        var remindersOn: Bool
        var isPaused: Bool
        /// Check-ins: "2026-12-03" day keys.
        var doneDays: [String]
        var skippedDays: [String]
        var anchorBehavior: String
    }

    struct JournalDTO: Codable, Equatable {
        var id: UUID
        var timestamp: Date
        var text: String
        var audioFileName: String?
        var duration: TimeInterval
        var transcribedOnDevice: Bool
    }

    struct FocusDTO: Codable, Equatable {
        var id: UUID
        var taskID: UUID?
        var startTime: Date
        var endTime: Date?
        var plannedDuration: TimeInterval
        var actualDuration: TimeInterval
        var intent: String
        var completed: Bool
        var endedEarly: Bool
    }

    struct CaptureDTO: Codable, Equatable {
        var id: UUID
        var createdAt: Date
        var heardText: String
        var text: String
        var spoken: Bool
        var languageCode: String
        var taskIDs: [UUID]
    }
    
    struct PomodoroDTO: Codable, Equatable {
        var id: UUID
        var startedAt: Date
        var endedAt: Date?
        var plannedDuration: Int
        var actualDuration: Int
        var keptGoing: Bool
        var completedFullDuration: Bool
        var taskTitle: String
    }
    
    struct ThoughtCheckDTO: Codable, Equatable {
        var id: UUID
        var createdAt: Date
        var aboutWhat: String
        var worry: String
        var kinderThought: String
        var smallestStep: String
    }
    
    struct WeeklyPlanDTO: Codable, Equatable {
        var id: UUID
        var weekStartDate: Date
        var createdAt: Date
        var intentions: [String]
        var lastWeekReflection: String
    }

    /// Plain settings values only.
    enum SettingValue: Codable, Equatable {
        case bool(Bool)
        case int(Int)
        case double(Double)
        case string(String)
        case strings([String])

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b); return }
            if let i = try? c.decode(Int.self) { self = .int(i); return }
            if let d = try? c.decode(Double.self) { self = .double(d); return }
            if let s = try? c.decode(String.self) { self = .string(s); return }
            self = .strings(try c.decode([String].self))
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .bool(let v): try c.encode(v)
            case .int(let v): try c.encode(v)
            case .double(let v): try c.encode(v)
            case .string(let v): try c.encode(v)
            case .strings(let v): try c.encode(v)
            }
        }

        /// From a UserDefaults value. Nil for anything that is not plain.
        init?(any: Any) {
            if let v = any as? String { self = .string(v); return }
            if let v = any as? [String] { self = .strings(v); return }
            if let n = any as? NSNumber {
                if CFGetTypeID(n) == CFBooleanGetTypeID() {
                    self = .bool(n.boolValue)
                } else if CFNumberIsFloatType(n) {
                    self = .double(n.doubleValue)
                } else {
                    self = .int(n.intValue)
                }
                return
            }
            return nil
        }

        var plistValue: Any {
            switch self {
            case .bool(let v): return v
            case .int(let v): return v
            case .double(let v): return v
            case .string(let v): return v
            case .strings(let v): return v
            }
        }
    }

    // MARK: - Settings filter

    /// Settings that never go into a backup: secrets, per-Mac links and
    /// bookkeeping. The Composio key is in the Keychain and never in
    /// UserDefaults, but anything that even sounds like a secret is dropped.
    static func isExportableSetting(_ key: String) -> Bool {
        guard key.hasPrefix("yapi.") else { return false }
        let k = key.lowercased()
        let blocked = ["composio", "apikey", "api_key", "secret", "token", "password", "bookmark", "backup.last", "draft"]
        return !blocked.contains { k.contains($0) }
    }

    static func exportableSettings(from all: [String: Any]) -> [String: SettingValue] {
        var out: [String: SettingValue] = [:]
        for (key, value) in all where isExportableSetting(key) {
            if let v = SettingValue(any: value) { out[key] = v }
        }
        return out
    }

    // MARK: - File

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func encoded() throws -> Data { try Self.encoder().encode(self) }

    enum ReadError: Error, Equatable {
        case notAYapiBackup
        case newerVersion(Int)
    }

    static func decode(_ data: Data) throws -> YapiBackup {
        struct Header: Decodable { var schemaVersion: Int?; var app: String? }
        let header = try decoder().decode(Header.self, from: data)
        guard header.app == "Yapi", let version = header.schemaVersion else { throw ReadError.notAYapiBackup }
        guard version <= currentSchemaVersion else { throw ReadError.newerVersion(version) }
        return try decoder().decode(YapiBackup.self, from: data)
    }

    /// "Yapi-Backup-2026-12-03.yapibackup"
    static func fileName(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "Yapi-Backup-%04d-%02d-%02d.%@", c.year ?? 0, c.month ?? 0, c.day ?? 0, fileExtension)
    }

    // MARK: - Counts and merge plan

    struct Counts: Equatable {
        var tasks = 0, habits = 0, checkIns = 0, journal = 0, folders = 0, people = 0, focus = 0, captures = 0, pomodoros = 0, thoughtChecks = 0, weeklyPlans = 0, settings = 0
    }

    var counts: Counts {
        Counts(
            tasks: tasks.count,
            habits: habits.count,
            checkIns: habits.reduce(0) { $0 + $1.doneDays.count },
            journal: journal.count,
            folders: folders.count,
            people: people.count,
            focus: focusSessions.count,
            captures: captures.count,
            pomodoros: pomodoroSessions.count,
            thoughtChecks: thoughtChecks.count,
            weeklyPlans: weeklyPlans.count,
            settings: settings.count
        )
    }

    /// For merge: which incoming items are new (by id). Existing ones are kept
    /// as they are on this Mac; habits that exist on both get the union of
    /// check-in days.
    struct MergePlan: Equatable {
        var newTasks: Int
        var newHabits: Int
        var newJournal: Int
        var newFolders: Int
        var skipped: Int
    }

    func mergePlan(existingTaskIDs: Set<UUID>, existingHabitIDs: Set<UUID>, existingJournalIDs: Set<UUID>, existingFolderNames: Set<String>) -> MergePlan {
        let t = tasks.filter { !existingTaskIDs.contains($0.id) }.count
        let h = habits.filter { !existingHabitIDs.contains($0.id) }.count
        let j = journal.filter { !existingJournalIDs.contains($0.id) }.count
        let f = folders.filter { !existingFolderNames.contains($0.name.lowercased()) }.count
        let skipped = (tasks.count - t) + (habits.count - h) + (journal.count - j)
        return MergePlan(newTasks: t, newHabits: h, newJournal: j, newFolders: f, skipped: skipped)
    }

    /// Union of check-in days, sorted, for a habit present on both Macs.
    static func mergedDays(_ a: [String], _ b: [String]) -> [String] {
        Array(Set(a).union(b)).sorted()
    }
}
