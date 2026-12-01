import Foundation

/// Deterministic text rules shared by the rule-based parser and the on-device
/// parser merge. Pure Foundation (regex only), so it behaves the same everywhere.
enum TextRules {

    // MARK: - Regex helpers

    static func regex(_ pattern: String, caseInsensitive: Bool = true) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    static func firstMatch(_ re: NSRegularExpression?, in text: String) -> NSTextCheckingResult? {
        re?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    }

    static func substring(_ text: String, _ range: NSRange) -> String? {
        guard range.location != NSNotFound, let r = Range(range, in: text) else { return nil }
        return String(text[r])
    }

    static func removing(_ range: NSRange, from text: String) -> String {
        guard let r = Range(range, in: text) else { return text }
        // Same UTF-16 length, so other NSRanges into the original text stay valid.
        var copy = text
        copy.replaceSubrange(r, with: String(repeating: " ", count: range.length))
        return copy
    }

    // MARK: - Duration

    private static let durationPattern = regex(
        #"\b(?:for|takes?|about|around|~)\s+(?:about\s+|around\s+|~\s*)?(an?|half an|\d+(?:\.\d+)?)\s*(hours?|hrs?|h|minutes?|mins?|m)\b"#
    )

    /// Finds "for 2 hours", "for 45 min", "for half an hour". Returns seconds (no buffer) and the phrase range.
    static func statedDuration(in text: String) -> (seconds: TimeInterval, range: NSRange)? {
        guard let m = firstMatch(durationPattern, in: text),
              let amountText = substring(text, m.range(at: 1))?.lowercased(),
              let unit = substring(text, m.range(at: 2))?.lowercased() else { return nil }
        let amount: Double
        switch amountText {
        case "a", "an": amount = 1
        case "half an": amount = 0.5
        default: amount = Double(amountText) ?? 0
        }
        guard amount > 0 else { return nil }
        let isHours = unit.hasPrefix("h")
        let seconds = amount * (isHours ? 3600 : 60)
        guard seconds >= 60, seconds <= 12 * 3600 else { return nil }
        return (seconds, m.range)
    }

    /// Time-blindness buffer: +10%, at least 5 minutes.
    static func withBuffer(_ seconds: TimeInterval) -> TimeInterval {
        seconds + max(seconds * 0.1, 300)
    }

    /// A gentle default when nothing was said, based on what the task sounds like.
    static func defaultDuration(for text: String) -> TimeInterval {
        let t = text.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { containsWord($0, in: t) } }
        if has(["exam", "midterm", "endterm", "hackathon"]) { return 2 * 3600 }
        if has(["class", "lecture", "interview", "workshop"]) { return 3600 }
        if has(["meeting", "standup", "session"]) { return 45 * 60 }
        if has(["call", "text", "email", "mail", "message", "ping", "reply", "pay", "book"]) { return 15 * 60 }
        return 30 * 60
    }

    // MARK: - Time words

    private static let clockPattern = regex(#"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)|\b\d{1,2}:\d{2}\b|\b(noon|midnight)\b"#)
    private static let partOfDayPattern = regex(#"\b(morning|afternoon|evening|tonight|night|lunch|after\s+class)\b"#)
    private static let dayPattern = regex(
        #"\b(today|tomorrow|tmrw|tmr|tonight|day after|next week|this week|weekend|mon(day)?|tue(s|sday)?|wed(nesday)?|thu(rs|rsday)?|fri(day)?|sat(urday)?|sun(day)?|jan(uary)?|feb(ruary)?|mar(ch)?|apr(il)?|may|june?|july?|aug(ust)?|sep(t|tember)?|oct(ober)?|nov(ember)?|dec(ember)?|\d{1,2}(st|nd|rd|th)|in\s+\d+\s+(days?|weeks?|hours?|mins?|minutes?))\b"#
    )

    static func hasClockTime(_ text: String) -> Bool { firstMatch(clockPattern, in: text) != nil }
    static func partOfDay(_ text: String) -> String? {
        guard let m = firstMatch(partOfDayPattern, in: text) else { return nil }
        return substring(text, m.range(at: 1))?.lowercased()
    }
    static func hasDayWords(_ text: String) -> Bool { firstMatch(dayPattern, in: text) != nil }
    /// Any hint at all that the user mentioned a when. Used to stop a model from inventing a time.
    static func mentionsTime(_ text: String) -> Bool {
        hasClockTime(text) || partOfDay(text) != nil || hasDayWords(text)
    }

    /// Default clock hour for a part of day.
    static func hour(forPartOfDay part: String) -> Int? {
        switch part {
        case "morning": return 9
        case "lunch": return 13
        case "afternoon", "after class": return 15
        case "evening": return 18
        case "tonight": return 20
        case "night": return 21
        default: return nil
        }
    }

    // MARK: - Title

    private static let fillerPrefix = regex(
        #"^\s*(yapi[,:]?\s+)?(please\s+)?(remind me to|remember to|don'?t forget to|i need to|i have to|i must|i should|i want to|need to|have to|gotta|todo:?|to do:?|task:?)\s+"#
    )
    private static let danglingTail = regex(#"(\s+(at|on|by|for|in|from|around|before|after|this|next|the))+\s*$"#)
    private static let danglingHead = regex(#"^\s*(at|on|by|for|in|from|around|before|after)\s+"#)

    /// Turns "remind me to call mom tomorrow at 6pm for 20 min" into "Call mom",
    /// given the ranges already understood as a date and a duration.
    static func cleanTitle(_ input: String, removing ranges: [NSRange]) -> String {
        var text = input
        // Remove from the end backwards so earlier ranges stay valid.
        for range in ranges.sorted(by: { $0.location > $1.location }) {
            text = removing(range, from: text)
        }
        func strip(_ re: NSRegularExpression?) {
            guard let re else { return }
            text = re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        }
        strip(fillerPrefix)
        text = text.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        strip(danglingTail)
        strip(danglingHead)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:-–—")))
        guard !text.isEmpty else {
            return input.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    // MARK: - Folders

    static func containsWord(_ word: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: word)
        return firstMatch(regex("(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])"), in: text) != nil
    }

    /// Best folder by whole-word keyword hits. Nil means "unsure", which becomes Inbox.
    static func classifyFolder(_ text: String, folders: [FolderSeed]) -> String? {
        var best: (name: String, score: Int, order: Int)?
        for folder in folders where !folder.keywords.isEmpty {
            let score = folder.keywords.reduce(0) { $0 + (containsWord($1, in: text) ? max(1, $1.split(separator: " ").count) : 0) }
            guard score > 0 else { continue }
            if best == nil || score > best!.score || (score == best!.score && folder.sortOrder < best!.order) {
                best = (folder.name, score, folder.sortOrder)
            }
        }
        return best?.name
    }

    // MARK: - People

    private static let notNames: Set<String> = [
        "i", "me", "my", "we", "us", "you", "him", "her", "them", "the", "a", "an", "it", "this", "that",
        "today", "tomorrow", "tonight", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october",
        "november", "december", "class", "team", "everyone", "yapi", "iim", "bipa", "dipl", "pr", "mba"
    ]

    private static let verbBeforeName = regex(
        #"\b(?:with|call|text|email|mail|message|meet|ping|ask|tell|remind|thank|wish|visit|pick up|drop|send|reply to|dm)\s+([A-Z][\p{L}'’-]+(?:\s+[A-Z][\p{L}'’-]+)?)"#,
        caseInsensitive: false
    )
    private static let possessiveName = regex(#"\b([A-Z][\p{L}-]+)['’]s\b"#, caseInsensitive: false)

    /// Light heuristics that catch names NLTagger misses in short, lowercase-ish notes.
    static func heuristicNames(in text: String) -> [String] {
        var found: [String] = []
        for re in [verbBeforeName, possessiveName] {
            re?.enumerateMatches(in: text, range: NSRange(text.startIndex..., in: text)) { m, _, _ in
                guard let m, let name = substring(text, m.range(at: 1)) else { return }
                let cleaned = name.replacingOccurrences(of: #"['’]s$"#, with: "", options: .regularExpression)
                let first = cleaned.split(separator: " ").first.map(String.init) ?? cleaned
                if !notNames.contains(first.lowercased()) { found.append(cleaned) }
            }
        }
        return found
    }

    /// Case-insensitive de-dupe that keeps first spelling and order.
    static func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in names {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard name.count >= 2, !notNames.contains(name.lowercased()) else { continue }
            if seen.insert(name.lowercased()).inserted { out.append(name) }
        }
        return out
    }
}
