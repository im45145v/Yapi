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
        "november", "december", "class", "team", "everyone", "yapi", "iim", "bipa", "dipl", "pr", "mba",
        // Relationship words are folders, not people.
        "mom", "mum", "mommy", "mummy", "dad", "daddy", "papa", "mother", "father", "sister", "brother",
        "sis", "bro", "wife", "husband", "boss", "grandma", "grandpa", "aunt", "uncle", "parents", "family"
    ]

    /// Words that start an ask ("Email Ashish") and must never become part of a
    /// name. NLTagger sometimes tags "Email Ashish Mala" as one person.
    static let leadingVerbs: Set<String> = [
        "email", "mail", "e-mail", "ask", "call", "text", "message", "msg", "ping", "tell",
        "meet", "remind", "dm", "whatsapp", "phone", "ring", "invite", "thank", "wish",
        "visit", "reply", "send", "contact", "follow", "see", "pay", "congratulate", "check"
    ]

    // Verb is case-insensitive ("Email" / "email"); the name must be capitalised.
    private static let verbBeforeName = regex(
        #"\b(?i:with|call|text|email|mail|message|meet|ping|ask|tell|remind|thank|wish|visit|pick up|drop|send|reply to|dm|whatsapp)\s+([A-Z][\p{L}'’-]+(?:\s+[A-Z][\p{L}'’-]+)?)"#,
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
                if let name = cleanName(cleaned) { found.append(name) }
            }
        }
        return found
    }

    /// Strips leading verbs ("Email Ashish Mala" → "Ashish Mala") and rejects
    /// words that aren't names. Nil when nothing name-like is left.
    static func cleanName(_ raw: String) -> String? {
        let trimSet = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        var words = raw.trimmingCharacters(in: trimSet)
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .map { String($0).trimmingCharacters(in: trimSet) }
            .filter { !$0.isEmpty }
        while let first = words.first, leadingVerbs.contains(first.lowercased()) {
            words.removeFirst()
        }
        while let last = words.last, leadingVerbs.contains(last.lowercased()) || notNames.contains(last.lowercased()) {
            words.removeLast()
        }
        guard let first = words.first, !notNames.contains(first.lowercased()) else { return nil }
        let name = words.joined(separator: " ")
        return name.count >= 2 ? name : nil
    }

    /// The spelling the user actually wrote (case-insensitive match), so a
    /// model's "Ashish Mala" never replaces a typed "Ashish Malla". Nil if the
    /// name isn't in the input at all.
    static func spellingInInput(_ name: String, input: String) -> String? {
        guard let range = input.range(of: name, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        // Must be whole words: "Al" inside "Alright" doesn't count.
        let before = range.lowerBound == input.startIndex ? nil : input[input.index(before: range.lowerBound)]
        let after = range.upperBound == input.endIndex ? nil : input[range.upperBound]
        if let before, before.isLetter { return nil }
        if let after, after.isLetter { return nil }
        return String(input[range])
    }

    /// Cleans, de-dupes and folds names into one list.
    /// - Leading verbs are removed.
    /// - With `input`, every name must appear in it and takes its spelling.
    /// - A name contained in a longer one ("Ashish" in "Ashish Malla") folds
    ///   into the longer one, so one person never becomes two.
    static func uniqueNames(_ names: [String], input: String? = nil) -> [String] {
        var cleaned: [String] = []
        for raw in names {
            guard var name = cleanName(raw) else { continue }
            if let input {
                guard let spelled = spellingInInput(name, input: input) else { continue }
                // Keep the user's letters; only lift an all-lowercase typed name.
                name = spelled == spelled.lowercased() ? spelled.capitalized : spelled
            }
            cleaned.append(name)
        }
        var out: [String] = []
        for name in cleaned {
            let lower = name.lowercased()
            if out.contains(where: { $0.lowercased() == lower }) { continue }
            // Folded into an existing longer name?
            if out.contains(where: { containsWords($0, lower) }) { continue }
            // Replaces shorter names already kept.
            out.removeAll { containsWords(name, $0.lowercased()) }
            out.append(name)
        }
        return out
    }

    /// True when `inner` is a whole-word part of `outer` (and shorter).
    private static func containsWords(_ outer: String, _ inner: String) -> Bool {
        let o = outer.lowercased().split(separator: " ").map(String.init)
        let i = inner.lowercased().split(separator: " ").map(String.init)
        guard !i.isEmpty, i.count < o.count else { return false }
        for start in 0...(o.count - i.count) where Array(o[start..<(start + i.count)]) == i {
            return true
        }
        return false
    }

    // MARK: - Titles

    /// Lowercased words of 3+ letters, used to check a model title is grounded.
    static func contentWords(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count >= 3 }
    }

    /// The model may tidy a title, never replace the ask. Accept its title only
    /// when it keeps the same first word (the verb: "Email", "Ask"), keeps every
    /// person the rules found, and mostly uses the user's own words.
    static func acceptsModelTitle(_ modelTitle: String, rulesTitle: String, people: [String]) -> Bool {
        let m = modelTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !m.isEmpty, m.count <= 140 else { return false }
        guard let rFirst = rulesTitle.split(separator: " ").first?.lowercased(),
              let mFirst = m.split(separator: " ").first?.lowercased(),
              rFirst == mFirst else { return false }
        let mLower = m.lowercased()
        for person in people where !mLower.contains(person.lowercased()) {
            return false
        }
        let mWords = contentWords(m)
        guard !mWords.isEmpty else { return false }
        let rWords = Set(contentWords(rulesTitle))
        let grounded = mWords.filter { rWords.contains($0) }.count
        return Double(grounded) / Double(mWords.count) >= 0.75
    }
}
