import Foundation

/// What a habit sentence turns into. The title keeps his words minus the
/// "when" phrases.
struct HabitDraft: Equatable {
    var title: String
    var recurrence: Recurrence
}

/// Spots repeating things in one captured part ("eat almonds every morning",
/// "every weekday after lunch take a walk", "0 8 * * * eat almonds").
/// Returns nil for one-off tasks, so the normal parser handles those.
///
/// Rules:
/// - Only clear repeat words make a habit (every day, daily, every morning,
///   weekdays, every Monday, every N days, every other day, a cron prefix).
/// - A time is kept only if he said one ("at 8", "7pm", "7:30"). A part of
///   day is kept as words. Nothing else is invented.
/// - Pure Foundation (regex), checked on Linux in LogicChecks.
enum HabitParser {
    private static func re(_ p: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: p, options: [.caseInsensitive])
    }

    private static let dayNames: [(String, Int)] = [
        ("sunday", 1), ("monday", 2), ("tuesday", 3), ("wednesday", 4), ("thursday", 5), ("friday", 6), ("saturday", 7),
        ("sun", 1), ("mon", 2), ("tue", 3), ("tues", 3), ("wed", 4), ("thu", 5), ("thur", 5), ("thurs", 5), ("fri", 6), ("sat", 7)
    ]
    private static let dayAlt = "sundays?|mondays?|tuesdays?|wednesdays?|thursdays?|fridays?|saturdays?|sun|mon|tues?|wed|thu(?:rs?)?|fri|sat"

    private static let cronPrefix = re(#"^\s*([0-9*/,\-]+\s+[0-9*/,\-]+\s+[0-9*/,\-]+\s+[0-9a-z*/,\-]+\s+[0-9a-z*/,\-]+)\s+(.+)$"#)
    private static let everyOtherDay = re(#"\b(?:every\s+other\s+day|on\s+alternate\s+days|alternate\s+days)\b"#)
    private static let everyNDays = re(#"\bevery\s+(\d{1,2}|two|three|four|five|six|seven)\s+days\b"#)
    private static let weekdaysRe = re(#"\b(?:every\s+(?:single\s+)?(?:weekday|working\s+day|work\s+day)|on\s+weekdays|weekdays|every\s+weekdays)\b"#)
    private static let weekendsRe = re(#"\b(?:every\s+weekend|on\s+weekends|weekends)\b"#)
    private static let namedDays = re("\\b(?:every|each)\\s+((?:\(dayAlt))(?:\\s*(?:,|and|&)\\s*(?:\(dayAlt)))*)\\b")
    private static let pluralDays = re("\\b((?:sundays|mondays|tuesdays|wednesdays|thursdays|fridays|saturdays)(?:\\s*(?:,|and|&)\\s*(?:sundays|mondays|tuesdays|wednesdays|thursdays|fridays|saturdays))*)\\b")
    private static let everyPart = re(#"\b(?:every|each)\s+(morning|afternoon|evening|night)\b|\b(nightly)\b"#)
    private static let dailyRe = re(#"\b(?:every\s*(?:single\s+)?day|everyday|daily|each\s+day)\b"#)

    private static let clockRe = re(#"\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)(?![a-z])|\bat\s+(\d{1,2})(?::(\d{2}))?\b(?!\s*(?:min|hour|hr|day|week|%))"#)
    private static let partRe = re(#"\b(after\s+lunch|after\s+dinner|before\s+bed(?:time)?|(?:in\s+the\s+)?(?:morning|afternoon|evening)|at\s+night)\b"#)

    static func parse(_ input: String) -> HabitDraft? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        // Cron first: "0 8 * * * eat almonds".
        if let m = cronPrefix?.firstMatch(in: text, range: full),
           let expr = substring(ns, m.range(at: 1)), CronSchedule(expr) != nil {
            let rest = substring(ns, m.range(at: 2)) ?? ""
            let title = TextRules.cleanTitle(rest, removing: [])
            guard !title.isEmpty else { return nil }
            var r = Recurrence()
            r.kind = .cron
            r.cron = CronSchedule(expr)?.expression
            return HabitDraft(title: title, recurrence: r)
        }

        var r = Recurrence()
        var removed: [NSRange] = []
        func take(_ range: NSRange) {
            guard range.location != NSNotFound, !removed.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return }
            removed.append(range)
        }

        var found = false
        if let m = everyOtherDay?.firstMatch(in: text, range: full) {
            r.kind = .daily; r.intervalDays = 2; take(m.range); found = true
        } else if let m = everyNDays?.firstMatch(in: text, range: full), let n = number(substring(ns, m.range(at: 1))) {
            r.kind = .daily; r.intervalDays = max(1, n); take(m.range); found = true
        } else if let m = weekdaysRe?.firstMatch(in: text, range: full) {
            r.kind = .weekly; r.weekdays = [2, 3, 4, 5, 6]; take(m.range); found = true
        } else if let m = weekendsRe?.firstMatch(in: text, range: full) {
            r.kind = .weekly; r.weekdays = [1, 7]; take(m.range); found = true
        } else if let m = namedDays?.firstMatch(in: text, range: full), let list = substring(ns, m.range(at: 1)) {
            r.kind = .weekly; r.weekdays = days(in: list); take(m.range); found = !r.weekdays.isEmpty
        } else if let m = pluralDays?.firstMatch(in: text, range: full), let list = substring(ns, m.range(at: 1)) {
            r.kind = .weekly; r.weekdays = days(in: list); take(m.range); found = !r.weekdays.isEmpty
        } else if let m = everyPart?.firstMatch(in: text, range: full) {
            r.kind = .daily
            let word = substring(ns, m.range(at: 1)) ?? "night"
            r.partOfDay = word.lowercased()
            take(m.range); found = true
        } else if let m = dailyRe?.firstMatch(in: text, range: full) {
            r.kind = .daily; take(m.range); found = true
        }
        guard found else { return nil }

        // "every morning every day" style leftovers: also drop a second daily word.
        if let m = dailyRe?.firstMatch(in: text, range: full) { take(m.range) }

        // Time he said.
        if let m = clockRe?.firstMatch(in: text, range: full) {
            let hasMeridiem = m.range(at: 1).location != NSNotFound
            let hText = substring(ns, m.range(at: hasMeridiem ? 1 : 4))
            let mText = substring(ns, m.range(at: hasMeridiem ? 2 : 5))
            let meridiem = substring(ns, m.range(at: 3))?.lowercased().replacingOccurrences(of: ".", with: "")
            if var h = hText.flatMap({ Int($0) }), (0...23).contains(h) {
                let minute = mText.flatMap { Int($0) } ?? 0
                if meridiem == "pm", h < 12 { h += 12 }
                if meridiem == "am", h == 12 { h = 0 }
                // "at 6" with no am/pm: 1 to 6 reads as evening, 7 to 12 as morning.
                if meridiem == nil, (1...6).contains(h) { h += 12 }
                if (0...59).contains(minute) {
                    r.hour = h
                    r.minute = minute
                    take(m.range)
                }
            }
        }
        // Part of day he said (kept as words, never turned into a clock).
        if r.partOfDay == nil, let m = partRe?.firstMatch(in: text, range: full), let phrase = substring(ns, m.range(at: 1)) {
            r.partOfDay = normalizedPart(phrase)
            take(m.range)
        } else if r.partOfDay != nil, let m = partRe?.firstMatch(in: text, range: full) {
            take(m.range)
        }
        if r.hour != nil, r.partOfDay != nil {
            // "every morning at 7": the clock wins, the words were the same thing.
            r.partOfDay = nil
        }

        let title = TextRules.cleanTitle(text, removing: removed)
        guard TaskSplitter.wordCount(title) >= 1, !title.isEmpty else { return nil }
        return HabitDraft(title: title, recurrence: r)
    }

    private static func normalizedPart(_ phrase: String) -> String {
        let p = phrase.lowercased()
        if p.contains("lunch") { return "after lunch" }
        if p.contains("dinner") { return "after dinner" }
        if p.contains("bed") { return "before bed" }
        if p.contains("morning") { return "morning" }
        if p.contains("afternoon") { return "afternoon" }
        if p.contains("evening") { return "evening" }
        return "night"
    }

    private static func days(in list: String) -> [Int] {
        let words = list.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        var out = Set<Int>()
        for w in words {
            let base = w.hasSuffix("s") && w.count > 3 ? String(w.dropLast()) : w
            if let d = dayNames.first(where: { $0.0 == base || $0.0 == w })?.1 { out.insert(d) }
        }
        return out.sorted()
    }

    private static func number(_ text: String?) -> Int? {
        guard let text else { return nil }
        if let n = Int(text) { return n }
        return ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7][text.lowercased()]
    }

    private static func substring(_ ns: NSString, _ range: NSRange) -> String? {
        guard range.location != NSNotFound else { return nil }
        return ns.substring(with: range)
    }
}
