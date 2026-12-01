import Foundation

/// A classic five-field cron schedule: minute hour day-of-month month day-of-week.
///
/// Supports `*`, numbers, lists (`1,15`), ranges (`1-5`), steps (`*/15`,
/// `8-18/2`) and day/month names (`mon`, `jan`). Day-of-week 0 and 7 are
/// Sunday. Like cron, when both day fields are restricted a day matches if
/// either one does.
///
/// Yapi evaluates it itself (no system cron, no launchd): it is only a way to
/// describe "when", and the app schedules local notifications from it.
struct CronSchedule: Equatable, Codable {
    let expression: String
    let minutes: Set<Int>
    let hours: Set<Int>
    let daysOfMonth: Set<Int>
    let months: Set<Int>
    /// Calendar weekdays, 1 = Sunday … 7 = Saturday.
    let weekdays: Set<Int>
    let domRestricted: Bool
    let dowRestricted: Bool

    private static let monthNames = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
                                     "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]
    private static let dayNames = ["sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6]

    init?(_ expression: String) {
        let fields = expression.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard fields.count == 5,
              let mins = Self.field(fields[0], 0...59, names: [:]),
              let hrs = Self.field(fields[1], 0...23, names: [:]),
              let dom = Self.field(fields[2], 1...31, names: [:]),
              let mon = Self.field(fields[3], 1...12, names: Self.monthNames),
              let dow = Self.field(fields[4], 0...7, names: Self.dayNames) else { return nil }
        self.expression = fields.joined(separator: " ")
        minutes = mins
        hours = hrs
        daysOfMonth = dom
        months = mon
        weekdays = Set(dow.map { $0 == 7 ? 1 : $0 + 1 })
        domRestricted = fields[2] != "*"
        dowRestricted = fields[4] != "*"
    }

    /// True when the text looks like it starts with a cron expression.
    static func looksLikeCron(_ token: String) -> Bool {
        token.range(of: #"^[0-9*/,\-]+$"#, options: .regularExpression) != nil
    }

    private static func field(_ text: String, _ bounds: ClosedRange<Int>, names: [String: Int]) -> Set<Int>? {
        var out = Set<Int>()
        for part in text.split(separator: ",").map(String.init) {
            var rangePart = part
            var step = 1
            if let slash = part.firstIndex(of: "/") {
                rangePart = String(part[..<slash])
                guard let s = Int(part[part.index(after: slash)...]), s > 0 else { return nil }
                step = s
            }
            var lo = bounds.lowerBound, hi = bounds.upperBound
            if rangePart != "*" {
                let ends = rangePart.split(separator: "-").map(String.init)
                guard ends.count == 1 || ends.count == 2 else { return nil }
                guard let a = value(ends[0], names) else { return nil }
                lo = a
                hi = ends.count == 2 ? (value(ends[1], names) ?? -1) : (part.contains("/") ? bounds.upperBound : a)
                guard bounds.contains(lo), bounds.contains(hi), lo <= hi else { return nil }
            }
            out.formUnion(stride(from: lo, through: hi, by: step))
        }
        return out.isEmpty ? nil : out
    }

    private static func value(_ text: String, _ names: [String: Int]) -> Int? {
        if let n = Int(text) { return n }
        return names[String(text.prefix(3))]
    }

    /// Does this schedule have any time on this calendar day?
    func occurs(onDay day: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.day, .month, .weekday], from: day)
        guard let d = c.day, let m = c.month, let w = c.weekday, months.contains(m) else { return false }
        let domOK = daysOfMonth.contains(d)
        let dowOK = weekdays.contains(w)
        switch (domRestricted, dowRestricted) {
        case (true, true): return domOK || dowOK
        case (true, false): return domOK
        case (false, true): return dowOK
        case (false, false): return true
        }
    }

    func matches(_ date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        guard let h = c.hour, let mi = c.minute else { return false }
        return hours.contains(h) && minutes.contains(mi) && occurs(onDay: date, calendar: calendar)
    }

    /// The first matching minute strictly after `date`, within about a year.
    func next(after date: Date, calendar: Calendar = .current) -> Date? {
        let startDay = calendar.startOfDay(for: date)
        let sortedHours = hours.sorted()
        let sortedMinutes = minutes.sorted()
        for offset in 0...366 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: startDay),
                  occurs(onDay: day, calendar: calendar) else { continue }
            for h in sortedHours {
                for m in sortedMinutes {
                    if let t = calendar.date(bySettingHour: h, minute: m, second: 0, of: day), t > date {
                        return t
                    }
                }
            }
        }
        return nil
    }

    func upcoming(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        var cursor = date
        while out.count < count, let n = next(after: cursor, calendar: calendar) {
            out.append(n)
            cursor = n
        }
        return out
    }

    /// Plain words for the common shapes; otherwise says it's custom.
    func describe(calendar: Calendar = .current) -> String {
        let single = hours.count == 1 && minutes.count == 1
        let time = single ? Recurrence.clockText(hour: hours.first!, minute: minutes.first!, calendar: calendar) : nil
        guard let time, months.count == 12 else { return String(format: Copy.cronCustom, expression) }
        switch (domRestricted, dowRestricted) {
        case (false, false):
            return String(format: Copy.recurEveryDayAt, time)
        case (false, true):
            return String(format: Copy.recurOnDaysAt, Recurrence.weekdayText(Array(weekdays), calendar: calendar), time)
        case (true, false) where daysOfMonth.count == 1:
            return String(format: Copy.recurMonthDayAt, daysOfMonth.first!, time)
        default:
            return String(format: Copy.cronCustom, expression)
        }
    }
}
