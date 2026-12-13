import Foundation

/// When a habit repeats. One small value, stored on the Habit as JSON, so
/// nothing is pre-made: each day asks "does it happen today?".
///
/// Times are only what he said. No time said → `hour == nil` and the habit is
/// "any time" that day. A part of day ("every morning", "after lunch") is kept
/// as words and only used to place it on the timeline, never as a fake clock.
struct Recurrence: Codable, Equatable {
    enum Kind: String, Codable {
        case daily      // every day (or every N days with intervalDays > 1)
        case weekly     // on chosen weekdays
        case cron       // five-field cron expression
    }

    var kind: Kind = .daily
    /// Calendar weekdays, 1 = Sunday … 7 = Saturday (weekly only).
    var weekdays: [Int] = []
    /// Every N days (daily only). 1 = every day.
    var intervalDays: Int = 1
    /// First day of the habit; counting for "every N days" starts here.
    var anchorDay: Date?
    var hour: Int?
    var minute: Int?
    /// "morning", "afternoon", "evening", "night", "after lunch", "after dinner", "before bed".
    var partOfDay: String?
    var cron: String?

    var hasExactTime: Bool {
        if kind == .cron, let cron, let c = CronSchedule(cron) { return c.hours.count == 1 && c.minutes.count == 1 }
        return hour != nil
    }

    // MARK: - Days

    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        let start = calendar.startOfDay(for: day)
        if let anchor = anchorDay, start < calendar.startOfDay(for: anchor) { return false }
        switch kind {
        case .daily:
            guard intervalDays > 1 else { return true }
            let anchor = calendar.startOfDay(for: anchorDay ?? start)
            let days = calendar.dateComponents([.day], from: anchor, to: start).day ?? 0
            return days % intervalDays == 0
        case .weekly:
            return weekdays.contains(calendar.component(.weekday, from: start))
        case .cron:
            guard let cron, let c = CronSchedule(cron) else { return false }
            return c.occurs(onDay: start, calendar: calendar)
        }
    }

    /// Exact time on that day, only if one was said (or the cron has one).
    func time(on day: Date, calendar: Calendar = .current) -> Date? {
        let start = calendar.startOfDay(for: day)
        if kind == .cron, let cron, let c = CronSchedule(cron), c.hours.count == 1, c.minutes.count == 1 {
            return calendar.date(bySettingHour: c.hours.first!, minute: c.minutes.first!, second: 0, of: start)
        }
        guard let hour else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute ?? 0, second: 0, of: start)
    }

    /// Where to place it on a day view. Exact hour, else the part of day, else nil.
    var placementHour: Int? {
        if let hour { return hour }
        if kind == .cron, let cron, let c = CronSchedule(cron), c.hours.count == 1 { return c.hours.first }
        return Self.hour(forPart: partOfDay)
    }

    static func hour(forPart part: String?) -> Int? {
        switch part {
        case "morning": return 9
        case "afternoon": return 15
        case "after lunch": return 14
        case "evening": return 18
        case "after dinner", "night": return 21
        case "before bed": return 22
        default: return nil
        }
    }

    /// Upcoming exact times (for local notifications). Empty without a time.
    func upcoming(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        if kind == .cron {
            guard let cron, let c = CronSchedule(cron) else { return [] }
            return c.upcoming(after: date, count: count, calendar: calendar)
        }
        guard hour != nil else { return [] }
        var out: [Date] = []
        var day = calendar.startOfDay(for: date)
        var guardDays = 0
        while out.count < count, guardDays < 400 {
            if occurs(on: day, calendar: calendar), let t = time(on: day, calendar: calendar), t > date {
                out.append(t)
            }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
            guardDays += 1
        }
        return out
    }

    /// The same schedule as cron, when it can be written that way.
    var cronExpression: String? {
        switch kind {
        case .cron: return cron
        case .daily:
            guard let hour, intervalDays == 1 else { return nil }
            return "\(minute ?? 0) \(hour) * * *"
        case .weekly:
            guard let hour, !weekdays.isEmpty else { return nil }
            let dows = weekdays.sorted().map { String($0 - 1) }.joined(separator: ",")
            return "\(minute ?? 0) \(hour) * * \(dows)"
        }
    }

    // MARK: - Words

    func describe(calendar: Calendar = .current) -> String {
        if kind == .cron, let cron, let c = CronSchedule(cron) { return c.describe(calendar: calendar) }
        let when: String? = hour.map { Self.clockText(hour: $0, minute: minute ?? 0, calendar: calendar) }
            ?? partOfDay.map { Self.partText($0) }
        switch kind {
        case .daily where intervalDays == 2:
            return when.map { String(format: Copy.recurEveryOtherDayAt, $0) } ?? Copy.recurEveryOtherDay
        case .daily where intervalDays > 2:
            return when.map { String(format: Copy.recurEveryNDaysAt, intervalDays, $0) } ?? String(format: Copy.recurEveryNDays, intervalDays)
        case .daily:
            if hour == nil, let part = partOfDay, ["morning", "afternoon", "evening", "night"].contains(part) {
                return String(format: Copy.recurEveryPart, Self.partText(part))
            }
            return when.map { String(format: Copy.recurEveryDayAt, $0) } ?? Copy.recurEveryDay
        case .weekly:
            let days = Self.weekdayText(weekdays, calendar: calendar)
            return when.map { String(format: Copy.recurOnDaysAt, days, $0) } ?? days
        case .cron:
            return Copy.recurEveryDay
        }
    }

    static func partText(_ part: String) -> String {
        switch part {
        case "morning": return Copy.habitPartMorning
        case "afternoon": return Copy.habitPartAfternoon
        case "evening": return Copy.habitPartEvening
        case "night": return Copy.habitPartNight
        case "after lunch": return Copy.habitPartAfterLunch
        case "after dinner": return Copy.habitPartAfterDinner
        case "before bed": return Copy.habitPartBeforeBed
        default: return part
        }
    }

    static func clockText(hour: Int, minute: Int, calendar: Calendar = .current) -> String {
        var c = DateComponents()
        c.year = 2001; c.month = 1; c.day = 1; c.hour = hour; c.minute = minute
        let date = calendar.date(from: c) ?? Date()
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateStyle = .none
        f.timeStyle = .short
        return f.string(from: date)
    }

    static func weekdayText(_ days: [Int], calendar: Calendar = .current) -> String {
        let set = Set(days)
        if set == [2, 3, 4, 5, 6] { return Copy.recurWeekdays }
        if set == [1, 7] { return Copy.recurWeekends }
        if set.count == 7 { return Copy.recurEveryDay }
        // Monday-first order reads more naturally.
        let order = [2, 3, 4, 5, 6, 7, 1]
        let names = order.filter { set.contains($0) }.map { Copy.weekdayPlural[$0 - 1] }
        if names.count <= 1 { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " " + Copy.andWord + " " + names.last!
    }
}
