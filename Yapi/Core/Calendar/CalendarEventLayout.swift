import Foundation

/// Pure rules for placing read-only calendar events (Mac Calendar, Google)
/// on Yapi's week and month views. No EventKit, no SwiftUI, so it is checked
/// on Linux in LogicChecks.
enum CalendarEventLayout {
    /// The start of `day` and the start of the next day.
    static func bounds(of day: Date, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return (start, end)
    }

    /// True when the event has any time inside that day. An event that ends
    /// exactly at midnight does not touch the next day.
    static func touches(start: Date, end: Date, day: Date, calendar: Calendar = .current) -> Bool {
        let b = bounds(of: day, calendar: calendar)
        let effectiveEnd = max(end, start)
        if effectiveEnd == start { return start >= b.start && start < b.end }
        return start < b.end && effectiveEnd > b.start
    }

    /// The part of an event that falls on `day`, for a block on the time grid.
    /// Nil when it doesn't touch the day. A zero-length event keeps its start.
    static func clamp(start: Date, end: Date, to day: Date, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        guard touches(start: start, end: end, day: day, calendar: calendar) else { return nil }
        let b = bounds(of: day, calendar: calendar)
        return (max(start, b.start), min(max(end, start), b.end))
    }

    /// The hour rows (0...23) a block on `day`'s column needs. A block that
    /// runs to midnight or past it (23:00 to 00:00, or a late task that
    /// spills into tomorrow) needs the last row, 23, not hour 0 of the next
    /// day. One that began before the day needs the first row.
    static func hourRows(start: Date, end: Date, day: Date, calendar: Calendar = .current) -> ClosedRange<Int> {
        let b = bounds(of: day, calendar: calendar)
        let first = start <= b.start ? 0 : calendar.component(.hour, from: start)
        let last = max(end, start) >= b.end ? 23 : calendar.component(.hour, from: max(end, start))
        return first...max(first, last)
    }

    /// Hours the week grid shows: `base` (7 AM to 11 PM), stretched to fit
    /// every block's rows, kept inside 0...23.
    static func visibleHours(_ rows: [ClosedRange<Int>], base: ClosedRange<Int> = 7...22) -> ClosedRange<Int> {
        var lo = base.lowerBound, hi = base.upperBound
        for r in rows {
            lo = min(lo, r.lowerBound)
            hi = max(hi, r.upperBound)
        }
        lo = min(23, max(0, lo))
        return lo...min(23, max(lo, hi))
    }

    /// The days (start of day) an event touches among `days`.
    static func days(for start: Date, end: Date, among days: [Date], calendar: Calendar = .current) -> [Date] {
        days.map { calendar.startOfDay(for: $0) }
            .filter { touches(start: start, end: end, day: $0, calendar: calendar) }
    }

    /// One key per event so the same meeting seen twice (Google synced into
    /// the Mac Calendar, and read again from Google) shows once.
    static func dedupeKey(title: String, start: Date, isAllDay: Bool) -> String {
        let t = title.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return "\(t)|\(Int(start.timeIntervalSince1970 / 60))|\(isAllDay)"
    }

    /// Keeps the first of each key, in order.
    static func deduped<T>(_ items: [T], key: (T) -> String) -> [T] {
        var seen = Set<String>()
        return items.filter { seen.insert(key($0)).inserted }
    }

    /// All-day first, then by start, then by title, so the order never jumps.
    static func ordered(_ a: (isAllDay: Bool, start: Date, title: String), _ b: (isAllDay: Bool, start: Date, title: String)) -> Bool {
        if a.isAllDay != b.isAllDay { return a.isAllDay }
        if a.start != b.start { return a.start < b.start }
        return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
    }
}
