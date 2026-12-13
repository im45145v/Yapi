import Foundation

/// Where "move X to …" should land.
struct MoveTarget: Equatable {
    enum Day: Equatable {
        case today
        case tomorrow
        case evening          // "tonight", "this evening", "later today"
        case nextWeek         // next Monday
        case weekday(Int)     // Calendar weekday, 1 = Sunday
    }
    var day: Day
    var hour: Int?
    var minute: Int?

    /// The new day (start of day) and time. With no time said, a task that
    /// had a clock time keeps it on the new day; an untimed task stays untimed.
    func resolve(now: Date, currentTime: Date?, calendar: Calendar = .current) -> (day: Date, time: Date?) {
        let today = calendar.startOfDay(for: now)
        var day: Date
        var hour = self.hour
        var minute = self.minute
        switch self.day {
        case .today:
            day = today
        case .tomorrow:
            day = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        case .evening:
            day = today
            if hour == nil {
                if calendar.component(.hour, from: now) < 18 {
                    hour = 18; minute = 0
                } else {
                    let inAnHour = now.addingTimeInterval(3600)
                    return (calendar.startOfDay(for: inAnHour), calendar.date(bySetting: .second, value: 0, of: inAnHour))
                }
            }
        case .nextWeek:
            let weekday = calendar.component(.weekday, from: today)
            let toMonday = (9 - weekday) % 7
            day = calendar.date(byAdding: .day, value: toMonday == 0 ? 7 : toMonday, to: today) ?? today
        case .weekday(let target):
            let weekday = calendar.component(.weekday, from: today)
            var ahead = (target - weekday + 7) % 7
            if ahead == 0 { ahead = 7 }
            day = calendar.date(byAdding: .day, value: ahead, to: today) ?? today
        }
        if hour == nil, let currentTime {
            let c = calendar.dateComponents([.hour, .minute], from: currentTime)
            hour = c.hour
            minute = c.minute
        }
        guard let h = hour else { return (day, nil) }
        return (day, calendar.date(bySettingHour: h, minute: minute ?? 0, second: 0, of: day))
    }
}

/// Things he says about items that already exist, instead of new tasks.
/// "I finished the Maggi", "move the SORM assignment to tomorrow",
/// "skip almonds today". Only clear phrasings at the start of a part count.
/// The query is matched against open items by `ItemMatcher`; with no match
/// nothing is created or changed.
enum CaptureCommand: Equatable {
    case complete(query: String)
    case move(query: String, to: MoveTarget)
    case skipToday(query: String)

    var query: String {
        switch self {
        case .complete(let q), .skipToday(let q): return q
        case .move(let q, _): return q
        }
    }

    private static func re(_ p: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: p, options: [.caseInsensitive])
    }

    private static let completeRes: [NSRegularExpression?] = [
        re(#"^(?:ok(?:ay)?[, ]+)?(?:i\s+(?:have\s+|just\s+|already\s+)*)?(?:finished|completed|done\s+with|ticked\s+off)\s+(.+?)(?:\s+(?:already|just\s+now|now))?$"#),
        re(#"^(?:i'?m|i\s+am)\s+done\s+with\s+(.+)$"#),
        re(#"^(?:mark|tick\s+off|check\s+off|cross\s+off)\s+(.+?)(?:\s+(?:as\s+)?(?:done|complete|completed|finished))?$"#),
        re(#"^(.+?)\s+(?:is|are)\s+(?:done|finished|complete)$"#)
    ]
    private static let moveRe = re(#"^(?:please\s+)?(?:move|push|shift|reschedule|postpone|bump|delay)\s+(.+?)\s+(?:to|till|until|for|over\s+to)\s+(.+)$"#)
    private static let moveBareRe = re(#"^(?:please\s+)?(?:move|push|postpone|bump|delay)\s+(.+?)\s+((?:to\s+)?(?:tomorrow|tonight|this\s+evening|later\s+today|next\s+week)(?:\s+.*)?)$"#)
    private static let skipRe = re(#"^(?:skip|skipping|not\s+doing|no)\s+(.+?)(?:\s+(?:today|for\s+today|this\s+time))?$"#)

    static func parse(_ input: String) -> CaptureCommand? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!")))
        guard !text.isEmpty else { return nil }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }

        if let m = moveRe?.firstMatch(in: text, range: full) ?? moveBareRe?.firstMatch(in: text, range: full),
           let q = group(m, 1), let t = group(m, 2), let target = target(t) {
            let query = cleanQuery(q)
            return query.isEmpty ? nil : .move(query: query, to: target)
        }
        if let m = skipRe?.firstMatch(in: text, range: full), let q = group(m, 1) {
            // "no" only counts with "today": "no sugar" is a habit wish, not a skip.
            let lower = text.lowercased()
            if lower.hasPrefix("no ") && !lower.hasSuffix("today") { return nil }
            let query = cleanQuery(q)
            return query.isEmpty ? nil : .skipToday(query: query)
        }
        for r in completeRes {
            if let m = r?.firstMatch(in: text, range: full), let q = group(m, 1) {
                let query = cleanQuery(q)
                return query.isEmpty ? nil : .complete(query: query)
            }
        }
        return nil
    }

    /// "tomorrow", "tomorrow at 5pm", "monday", "next week", "tonight", "5pm".
    static func target(_ raw: String) -> MoveTarget? {
        var t = " " + raw.lowercased().trimmingCharacters(in: .whitespaces) + " "
        t = t.replacingOccurrences(of: " to ", with: " ")
        var day: MoveTarget.Day?
        var hour: Int?
        var minute: Int?

        if t.contains(" tomorrow ") { day = .tomorrow }
        else if t.contains(" tonight ") || t.contains(" this evening ") || t.contains(" later today ") || t.contains(" evening ") { day = .evening }
        else if t.contains(" next week ") { day = .nextWeek }
        else if t.contains(" today ") { day = .today }
        else {
            let names = [("sunday", 1), ("monday", 2), ("tuesday", 3), ("wednesday", 4), ("thursday", 5), ("friday", 6), ("saturday", 7),
                         (" sun ", 1), (" mon ", 2), (" tue ", 3), (" wed ", 4), (" thu ", 5), (" fri ", 6), (" sat ", 7)]
            if let hit = names.first(where: { t.contains($0.0) }) { day = .weekday(hit.1) }
        }

        // Clock: "5pm", "5:30 pm", "at 17:00", "at 5".
        if let re = try? NSRegularExpression(pattern: #"(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|\bat\s+(\d{1,2})(?::(\d{2}))?\b"#, options: [.caseInsensitive]) {
            let ns = t as NSString
            if let m = re.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) {
                let mer = m.range(at: 3).location != NSNotFound
                let hr = m.range(at: mer ? 1 : 4), mr = m.range(at: mer ? 2 : 5)
                if var h = Int(ns.substring(with: hr)) {
                    let mi = mr.location == NSNotFound ? 0 : (Int(ns.substring(with: mr)) ?? 0)
                    if mer {
                        let pm = ns.substring(with: m.range(at: 3)).lowercased() == "pm"
                        if pm, h < 12 { h += 12 }
                        if !pm, h == 12 { h = 0 }
                    } else if (1...6).contains(h) {
                        h += 12
                    }
                    if (0...23).contains(h), (0...59).contains(mi) { hour = h; minute = mi }
                }
            }
        }
        // Part of day words, only if no clock.
        if hour == nil {
            if t.contains(" morning ") { hour = 9; minute = 0 }
            else if t.contains(" afternoon ") { hour = 15; minute = 0 }
        }
        if day == nil, hour != nil { day = .today }
        guard let day else { return nil }
        return MoveTarget(day: day, hour: hour, minute: minute)
    }

    /// "the SORM assignment" → "SORM assignment". Keeps his words otherwise.
    static func cleanQuery(_ raw: String) -> String {
        var q = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.")))
        for lead in ["the ", "my ", "that ", "this ", "our ", "a "] where q.lowercased().hasPrefix(lead) {
            q = String(q.dropFirst(lead.count))
        }
        for tail in [" task", " today", " for today"] where q.lowercased().hasSuffix(tail) {
            q = String(q.dropLast(tail.count))
        }
        return q.trimmingCharacters(in: .whitespaces)
    }
}

/// Finds which open item a spoken name means, by shared words. Returns nil
/// unless the match is clear, so nothing random gets ticked off.
enum ItemMatcher {
    struct Candidate {
        let id: UUID
        let title: String
    }

    private static let stop: Set<String> = ["the", "a", "an", "my", "to", "for", "of", "and", "with", "on", "in", "at", "task", "today", "it"]

    static func tokens(_ text: String) -> Set<String> {
        let words = text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return Set(words.filter { !stop.contains($0) }.map { w in
            w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : w
        })
    }

    /// Candidates should come in priority order (today's first); ties keep that order.
    static func best(_ query: String, in candidates: [Candidate]) -> UUID? {
        let q = tokens(query)
        guard !q.isEmpty else { return nil }
        var bestID: UUID?
        var bestScore = 0.0
        for c in candidates {
            let t = tokens(c.title)
            guard !t.isEmpty else { continue }
            let shared = q.intersection(t)
            guard shared.contains(where: { $0.count >= 3 }) else { continue }
            // Most of what he said must be in the title.
            let coverage = Double(shared.count) / Double(q.count)
            guard coverage >= 0.6 else { continue }
            let score = coverage + 0.1 * Double(shared.count) / Double(t.count)
            if score > bestScore + 0.0001 {
                bestScore = score
                bestID = c.id
            }
        }
        return bestID
    }
}
