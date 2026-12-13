import Foundation

/// Small, shared formatters. Pure Foundation so it can be unit-checked anywhere.
enum Format {
    /// "45m", "1h 10m", "2h"
    static func minutes(_ seconds: TimeInterval) -> String {
        let total = max(0, Int((seconds / 60).rounded()))
        let h = total / 60
        let m = total % 60
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    /// "12 minutes", "1 hour 5 minutes": the same rounding as `minutes(_:)`,
    /// in words, for VoiceOver.
    static func spokenMinutes(_ seconds: TimeInterval) -> String {
        let total = max(0, Int((seconds / 60).rounded()))
        if total == 0 && seconds > 0 { return Copy.a11yLessThanMinute }
        let h = total / 60
        let m = total % 60
        let hourPart = h == 1 ? Copy.a11yOneHour : String(format: Copy.a11yHours, h)
        let minutePart = m == 1 ? Copy.a11yOneMinute : String(format: Copy.a11yMinutes, m)
        if h == 0 { return minutePart }
        if m == 0 { return hourPart }
        return hourPart + " " + minutePart
    }

    /// "9:41 PM" in the user's locale.
    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f.string(from: date)
    }

    /// "Tue 2 Dec" style, locale aware.
    static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f.string(from: date)
    }

    /// "December 2026"
    static func monthYear(_ date: Date) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return f.string(from: date)
    }

    /// "Mon"
    static func weekdayShort(_ date: Date) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE")
        return f.string(from: date)
    }

    /// "Tuesday, 1 December"
    static func longDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return f.string(from: date)
    }

    /// "Today 6:00 PM", "Tomorrow", "Fri 5 Dec 10:00 AM"
    static func when(day: Date?, time: Date?, now: Date = Date()) -> String? {
        let cal = Calendar.current
        guard let anchor = time ?? day else { return nil }
        let dayPart: String
        if cal.isDate(anchor, inSameDayAs: now) {
            dayPart = Copy.whenToday
        } else if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(anchor, inSameDayAs: tomorrow) {
            dayPart = Copy.whenTomorrow
        } else {
            dayPart = Self.day(anchor)
        }
        if let time { return "\(dayPart) \(Self.time(time))" }
        return dayPart
    }

    /// "in 25m", "in 2h 5m", "now"
    static func relative(to date: Date, now: Date = Date()) -> String {
        let interval = date.timeIntervalSince(now)
        if interval < 60 && interval > -60 { return Copy.relativeNow }
        if interval > 0 { return String(format: Copy.relativeIn, minutes(interval)) }
        return String(format: Copy.relativeAgo, minutes(-interval))
    }

    /// "1:05" for audio and timers
    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
