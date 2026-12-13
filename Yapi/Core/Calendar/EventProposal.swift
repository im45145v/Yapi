import Foundation

/// A calendar event Yapi proposes from what he said. Nothing is created from
/// this on its own: it is only shown on a confirmation card, and only his
/// click on "Add to Google Calendar" sends it anywhere.
struct EventProposal: Equatable {
    var title: String
    var start: Date
    var durationMinutes: Int
    /// He said how long ("for 30 min", "4 to 5pm"). Otherwise 30 min, shown as a guess.
    var durationWasStated: Bool
    /// He said a clock time or part of day. Otherwise the card asks him to pick.
    var timeWasStated: Bool

    var end: Date { start.addingTimeInterval(TimeInterval(durationMinutes * 60)) }

    static let defaultMinutes = 30
}

/// Pure Foundation parsing for "add to calendar" capture. No network.
/// The on-device model (when on and available) can refine the title and time
/// afterwards; this is the always-available base.
enum EventProposalParser {

    // MARK: - Intent

    /// "calendar: dentist friday 10am"
    private static let colonPrefix = TextRules.regex(#"^\s*(?:google\s+)?cal(?:endar)?\s*:\s*"#)
    /// "add to my google calendar dentist friday 10am"
    private static let addToPrefix = TextRules.regex(#"^\s*(?:please\s+)?(?:add|put|schedule|book)\s+(?:this\s+|it\s+)?(?:to|on|in|into)\s+(?:my\s+)?(?:google\s+)?calendar\b\s*[:,\-]?\s*"#)
    /// "add dentist friday 10am to my calendar"
    private static let verbPrefix = TextRules.regex(#"^\s*(?:please\s+)?(?:add|put|block|book)\s+"#)
    private static let calendarSuffix = TextRules.regex(#"\s*\b(?:to|on|in|into)\s+(?:my\s+)?(?:google\s+)?calendar\b\s*[.!]?\s*$"#)
    /// "schedule a meeting with Prem tomorrow 4pm"
    private static let schedulePrefix = TextRules.regex(#"^\s*(?:please\s+)?schedule\s+"#)

    /// When he clearly asked for a calendar event, returns the text without
    /// the "add to calendar" words. Nil for everything else (a normal task).
    static func explicitIntent(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let m = TextRules.firstMatch(colonPrefix, in: text) ?? TextRules.firstMatch(addToPrefix, in: text) {
            let rest = nonEmpty(TextRules.removing(m.range, from: text))
            return rest
        }
        if let suffix = TextRules.firstMatch(calendarSuffix, in: text) {
            var rest = TextRules.removing(suffix.range, from: text)
            if let verb = TextRules.firstMatch(verbPrefix, in: rest) {
                rest = TextRules.removing(verb.range, from: rest)
            }
            return nonEmpty(rest)
        }
        if let m = TextRules.firstMatch(schedulePrefix, in: text) {
            return nonEmpty(TextRules.removing(m.range, from: text))
        }
        return nil
    }

    /// Sounds like an event (meeting, call, appointment...) and has a clock
    /// time. Used to offer a quiet "Add to Google Calendar" next to a normal
    /// task. The task is still saved as usual.
    private static let eventWords = TextRules.regex(#"^\s*(?:a\s+|an\s+)?(?:meeting|meet|call|appointment|appt|interview|lunch|dinner|breakfast|coffee|sync|standup|stand-up|class|session|demo|review|1:1|one on one)\b"#)

    static func looksLikeEvent(_ input: String) -> Bool {
        TextRules.firstMatch(eventWords, in: input) != nil && TextRules.hasClockTime(input)
    }

    // MARK: - Parse

    /// "4 to 5pm", "4-5:30 pm", "from 10am till 11"
    private static let rangePattern = TextRules.regex(#"\b(?:from\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*(?:-|–|to|till|until)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b"#)
    /// "until 5pm" after a start time
    private static let untilPattern = TextRules.regex(#"\b(?:till|until)\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b"#)

    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> EventProposal? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var removable: [NSRange] = []
        var working = text

        // 1. Explicit duration ("for 30 min").
        var minutes: Int?
        if let stated = TextRules.statedDuration(in: working) {
            minutes = Int((stated.seconds / 60).rounded())
            removable.append(stated.range)
            working = TextRules.removing(stated.range, from: working)
        }

        // 2. A time range ("4 to 5pm"): start and end hours.
        var rangeStart: (hour: Int, minute: Int)?
        if let m = TextRules.firstMatch(rangePattern, in: working) {
            let endMeridiem = TextRules.substring(working, m.range(at: 6))?.lowercased()
            let startMeridiem = TextRules.substring(working, m.range(at: 3))?.lowercased() ?? endMeridiem
            if let sh = int(working, m.range(at: 1)), let eh = int(working, m.range(at: 4)) {
                let sm = int(working, m.range(at: 2)) ?? 0
                let em = int(working, m.range(at: 5)) ?? 0
                var s = to24(sh, startMeridiem)
                let e = to24(eh, endMeridiem)
                // "11 to 1pm": the start is in the morning.
                if s > e, m.range(at: 3).location == NSNotFound, s - 12 >= 0 { s -= 12 }
                let span = (e * 60 + em) - (s * 60 + sm)
                if span > 0, span <= 12 * 60 {
                    rangeStart = (s, sm)
                    if minutes == nil { minutes = span }
                    removable.append(m.range)
                    working = TextRules.removing(m.range, from: working)
                }
            }
        }

        // 3. Day and time.
        var day: Date?
        var time: Date?
        var detectedDuration: TimeInterval = 0
        #if canImport(Darwin)
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
           let match = detector.firstMatch(in: working, range: NSRange(working.startIndex..., in: working)),
           let date = match.date {
            let phrase = TextRules.substring(working, match.range) ?? ""
            let hasClock = TextRules.hasClockTime(phrase)
            let part = TextRules.partOfDay(phrase)
            day = calendar.startOfDay(for: date)
            if hasClock {
                time = date
            } else if let part, let hour = TextRules.hour(forPartOfDay: part) {
                time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date)
            }
            detectedDuration = match.duration
            if var t = time, !TextRules.hasDayWords(phrase), t < now.addingTimeInterval(-3600) {
                t = calendar.date(byAdding: .day, value: 1, to: t) ?? t
                time = t
                day = calendar.startOfDay(for: t)
            }
            removable.append(match.range)
            working = TextRules.removing(match.range, from: working)
        }
        #endif
        if let rangeStart {
            let base = day ?? calendar.startOfDay(for: now)
            var t = calendar.date(bySettingHour: rangeStart.hour, minute: rangeStart.minute, second: 0, of: base) ?? base
            if day == nil, t < now.addingTimeInterval(-3600) {
                t = calendar.date(byAdding: .day, value: 1, to: t) ?? t
            }
            time = t
            day = calendar.startOfDay(for: t)
        } else if time == nil, let part = TextRules.partOfDay(working), let hour = TextRules.hour(forPartOfDay: part) {
            let base = day ?? calendar.startOfDay(for: now)
            time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base)
        }

        // 4. "until 5pm" after a start time.
        if minutes == nil, let start = time, let m = TextRules.firstMatch(untilPattern, in: working),
           let h = int(working, m.range(at: 1)) {
            let mm = int(working, m.range(at: 2)) ?? 0
            let meridiem = TextRules.substring(working, m.range(at: 3))?.lowercased()
            if let end = calendar.date(bySettingHour: to24(h, meridiem), minute: mm, second: 0, of: start), end > start {
                minutes = Int(end.timeIntervalSince(start) / 60)
                removable.append(m.range)
            }
        }
        if minutes == nil, detectedDuration >= 60 {
            minutes = Int(detectedDuration / 60)
        }

        let timeWasStated = time != nil
        let start: Date
        if let time {
            start = time
        } else {
            // No time said: next whole hour today, or 9 AM on a later day. The
            // card shows this as a guess for him to change.
            let base = day ?? calendar.startOfDay(for: now)
            if calendar.isDate(base, inSameDayAs: now) {
                let nextHour = calendar.date(byAdding: .hour, value: 1, to: now) ?? now
                start = calendar.date(bySetting: .minute, value: 0, of: nextHour) ?? nextHour
            } else {
                start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: base) ?? base
            }
        }

        let title = TextRules.cleanTitle(text, removing: removable)
        let stated = minutes != nil
        return EventProposal(
            title: title,
            start: start,
            durationMinutes: max(5, min(minutes ?? EventProposal.defaultMinutes, 24 * 60)),
            durationWasStated: stated,
            timeWasStated: timeWasStated
        )
    }

    /// Composio's create-event tool takes hours (any) and minutes (0 to 59).
    static func split(minutes: Int) -> (hours: Int, minutes: Int) {
        (minutes / 60, minutes % 60)
    }

    /// "2026-12-04T16:00:00" in the given time zone (naive, paired with an IANA zone).
    static func naiveISO(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: date)
    }

    /// RFC 3339 with offset, for listing events.
    static func rfc3339(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = timeZone
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }

    // MARK: - Helpers

    private static func nonEmpty(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:-")))
        return t.isEmpty ? nil : t
    }

    private static func int(_ text: String, _ range: NSRange) -> Int? {
        guard range.location != NSNotFound, let s = TextRules.substring(text, range) else { return nil }
        return Int(s)
    }

    private static func to24(_ hour: Int, _ meridiem: String?) -> Int {
        guard let meridiem else { return hour == 24 ? 0 : hour }
        let pm = meridiem.hasPrefix("p")
        if hour == 12 { return pm ? 12 : 0 }
        return pm ? hour + 12 : hour
    }
}
