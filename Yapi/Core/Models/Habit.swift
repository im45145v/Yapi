import Foundation
import SwiftData

/// Something that repeats ("eat almonds every morning"). One row per habit,
/// never a pile of pre-made tasks: each day asks the recurrence whether it
/// happens, and check-ins are a small list of day keys.
///
/// Every property has a default so an existing store migrates lightly.
/// Missed days are not recorded anywhere. There is no streak.
@Model
final class Habit {
    var id: UUID = UUID()
    var title: String = ""
    /// His words, exactly as captured (after spelling fixes).
    var rawInput: String = ""
    var createdAt: Date = Date()
    /// `Recurrence` as JSON. Empty means "every day, any time".
    var recurrenceJSON: String = ""
    /// The same schedule as cron text when it can be written that way, kept so
    /// a future helper (for when Yapi is quit) can read it without decoding.
    var cron: String = ""
    var folderName: String?
    /// Opt-in per habit. Only fires when the habit has a time.
    var remindersOn: Bool = false
    var isPaused: Bool = false
    /// "yyyy-MM-dd" day keys he checked off, comma separated.
    var doneDaysRaw: String = ""
    /// Days he chose to skip ("skip almonds today"). Calm, not a miss: a
    /// skipped day just rests. Same "yyyy-MM-dd" keys.
    var skippedDaysRaw: String = ""
    
    /// Habit stacking (Tiny Habits): anchor behavior
    var anchorBehavior: String = ""

    init(title: String, rawInput: String, recurrence: Recurrence, folderName: String? = nil) {
        self.id = UUID()
        self.title = title
        self.rawInput = rawInput
        self.createdAt = Date()
        self.folderName = folderName
        var r = recurrence
        if r.anchorDay == nil { r.anchorDay = Calendar.current.startOfDay(for: Date()) }
        self.recurrence = r
    }

    var recurrence: Recurrence {
        get {
            guard let data = recurrenceJSON.data(using: .utf8),
                  let r = try? JSONDecoder().decode(Recurrence.self, from: data) else { return Recurrence() }
            return r
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let s = String(data: data, encoding: .utf8) {
                recurrenceJSON = s
            }
            cron = newValue.cronExpression ?? ""
        }
    }

    var schedule: String { recurrence.describe() }

    /// Schedule plus the habit-stacking anchor: "Every morning, after I make coffee".
    var scheduleLine: String { MethodsLogic.scheduleLine(schedule: schedule, anchor: anchorBehavior) }

    func occurs(on day: Date) -> Bool { !isPaused && recurrence.occurs(on: day) }

    static func dayKey(_ day: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private var doneDays: [String] { doneDaysRaw.split(separator: ",").map(String.init) }

    func isDone(on day: Date) -> Bool { doneDays.contains(Self.dayKey(day)) }

    var doneCount: Int { doneDays.count }

    func isSkipped(on day: Date) -> Bool {
        skippedDaysRaw.split(separator: ",").contains { String($0) == Self.dayKey(day) }
    }

    func setSkipped(_ skipped: Bool, on day: Date) {
        let key = Self.dayKey(day)
        var days = skippedDaysRaw.split(separator: ",").map(String.init).filter { $0 != key }
        if skipped { days.append(key) }
        skippedDaysRaw = days.suffix(400).joined(separator: ",")
    }

    /// Still something to do today: happens today, not done, not skipped.
    func isOpen(on day: Date) -> Bool { occurs(on: day) && !isDone(on: day) && !isSkipped(on: day) }

    func toggle(on day: Date) {
        let key = Self.dayKey(day)
        var days = doneDays
        if let i = days.firstIndex(of: key) { days.remove(at: i) } else { days.append(key) }
        // Keep it small: a bit over a year of check-ins.
        doneDaysRaw = days.suffix(400).joined(separator: ",")
    }
}
