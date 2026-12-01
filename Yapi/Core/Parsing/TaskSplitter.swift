import Foundation

/// Splits one stretch of speech or typing into separate tasks, but only at
/// clear boundaries. When in doubt it returns the whole thing as one task:
/// inventing an extra task is worse than saving one long one.
///
/// Splits on:
/// - new lines and numbered / bulleted lists
/// - "and then", "after that", "and also" (and Hindi "और फिर", "उसके बाद",
///   Telugu "ఆ తర్వాత")
/// - ", also" / ", then" / ", next" / ", plus" / ", and" when an action verb follows
/// - a bare "also" between two actions ("call mom also finish the essay")
/// - a new sentence that starts with its own action
///
/// Never splits a plain "and" inside one ask ("Email Ashish and tell him …").
/// Pure Foundation (regex only), so it is checked on Linux in LogicChecks.
enum TaskSplitter {

    /// Verbs that start a task. Used to decide whether a soft boundary really
    /// begins a new task. English only; other languages split only on the
    /// explicit markers and lists.
    static let actionVerbs: Set<String> = [
        "call", "email", "mail", "text", "message", "ask", "tell", "ping", "dm", "whatsapp", "reply",
        "finish", "submit", "complete", "do", "make", "write", "read", "review", "prepare", "draft",
        "fix", "clean", "meet", "go", "pick", "drop", "check", "schedule", "plan", "study", "practice",
        "practise", "cook", "order", "return", "file", "update", "start", "get", "renew", "apply", "pay",
        "buy", "book", "send", "visit", "remind", "learn", "watch", "upload", "push", "deploy", "print",
        "wash", "take", "bring", "cancel", "follow", "thank", "wish", "invite", "post", "share", "sign",
        "register", "revise", "practice", "attend", "join", "record", "edit", "design", "build", "test",
        "merge", "research", "find", "look", "sort", "organise", "organize", "move", "call", "phone",
        "ring", "collect", "grab", "feed", "walk", "exercise", "run", "clear", "reschedule", "confirm"
    ]

    /// Words that may come before the verb: "I need to call…", "also please text…".
    private static let fillerWords: Set<String> = [
        "i", "need", "to", "have", "want", "gotta", "got", "please", "also", "then", "and", "remind",
        "me", "dont", "don't", "forget", "should", "must", "will", "i'll", "ill", "lets", "let's", "can",
        "you", "plus", "next", "later", "quickly", "maybe"
    ]

    private static func re(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    // Strong: no verb check needed, only that both sides have some words.
    private static let strong = re(#"\s*[,;.!?]?\s*(?<![\p{L}])(?:and\s+then|and\s+after\s+that|after\s+that|and\s+also|और\s+फिर|उसके\s+बाद|ఆ\s+తర్వాత)(?![\p{L}])[,]?\s*"#)
    // Soft after a comma: needs a verb on the right.
    private static let commaSoft = re(#"\s*[,;]\s*(?:(?:also|then|next|plus|and)(?![\p{L}])[,]?\s*)"#)
    // New sentence: needs a verb on both sides.
    private static let sentence = re(#"(?<=[.!?])\s+(?:(?:also|then|next|plus|and)(?![\p{L}])[,]?\s*)?"#)
    // Bare "also" with no punctuation: needs a verb on both sides.
    private static let bareAlso = re(#"\s+also\s+"#)
    // Numbered items inline: "1. call mom 2. text Prem" / "1) … 2) …"
    private static let inlineNumber = re(#"(?:^|\s)(\d{1,2})[.)]\s+"#)
    private static let listMarker = re(#"^\s*(?:\d{1,2}[.)]|[-•*–])\s*"#)

    static func split(_ input: String) -> [String] {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }

        // 1. Lines / list items.
        let lines = text.components(separatedBy: .newlines)
            .map { strip(listMarker, from: $0) }
            .map(tidy)
            .filter { !$0.isEmpty }
        if lines.count > 1 {
            let parts = lines.flatMap(splitInline)
            return validated(parts, fallback: text)
        }

        // 2. Inline numbered list.
        if let numbered = splitNumbered(text), numbered.count > 1 {
            return validated(numbered.flatMap(splitInline), fallback: text)
        }

        // 3. Markers inside one line.
        return validated(splitInline(text), fallback: text)
    }

    // MARK: - Inline

    private static func splitInline(_ text: String) -> [String] {
        var parts = [text]
        parts = parts.flatMap { cut($0, with: strong, needsVerbRight: false, needsVerbLeft: false) }
        parts = parts.flatMap { cut($0, with: commaSoft, needsVerbRight: true, needsVerbLeft: false) }
        parts = parts.flatMap { cut($0, with: sentence, needsVerbRight: true, needsVerbLeft: true) }
        parts = parts.flatMap { cut($0, with: bareAlso, needsVerbRight: true, needsVerbLeft: true) }
        return parts.map(tidy).filter { !$0.isEmpty }
    }

    /// Cuts at every match whose sides pass the checks. A match that fails
    /// the checks is left in the text (it was part of one ask).
    private static func cut(_ text: String, with regex: NSRegularExpression?, needsVerbRight: Bool, needsVerbLeft: Bool) -> [String] {
        guard let regex else { return [text] }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [text] }

        var out: [String] = []
        var segmentStart = 0
        for m in matches {
            guard m.range.location > segmentStart else { continue }
            let left = ns.substring(with: NSRange(location: segmentStart, length: m.range.location - segmentStart))
            let rightStart = m.range.location + m.range.length
            guard rightStart < ns.length else { continue }
            let right = ns.substring(from: rightStart)
            guard wordCount(left) >= 2, wordCount(right) >= 2 else { continue }
            if needsVerbRight && !startsWithAction(right) { continue }
            if needsVerbLeft && !startsWithAction(left) { continue }
            out.append(left)
            segmentStart = rightStart
        }
        out.append(ns.substring(from: segmentStart))
        return out
    }

    private static func splitNumbered(_ text: String) -> [String]? {
        guard let inlineNumber else { return nil }
        let ns = text as NSString
        let matches = inlineNumber.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard matches.count >= 2 else { return nil }
        // Numbers must count 1, 2, 3… to be a list (not "meet at 2. bring 3 pens").
        for (i, m) in matches.enumerated() {
            guard Int(ns.substring(with: m.range(at: 1))) == i + 1 else { return nil }
        }
        let lead = ns.substring(to: matches[0].range.location).trimmingCharacters(in: .whitespaces)
        guard lead.isEmpty || lead.hasSuffix(":") else { return nil }
        var parts: [String] = []
        for (i, m) in matches.enumerated() {
            let start = m.range.location + m.range.length
            let end = i + 1 < matches.count ? matches[i + 1].range.location : ns.length
            parts.append(ns.substring(with: NSRange(location: start, length: max(0, end - start))))
        }
        return parts
    }

    // MARK: - Checks

    /// True when one of the first few words (after filler) is an action verb.
    static func startsWithAction(_ text: String) -> Bool {
        let words = text.lowercased()
            .split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" })
            .map(String.init)
        var checked = 0
        for word in words {
            if actionVerbs.contains(word) { return true }
            if fillerWords.contains(word) { continue }
            checked += 1
            if checked >= 1 { return false }
        }
        return false
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }.count
    }

    /// Any part that is too thin to be a task joins its neighbour. If that
    /// leaves one part, the whole input is one task.
    private static func validated(_ parts: [String], fallback: String) -> [String] {
        var merged: [String] = []
        for part in parts.map(tidy) where !part.isEmpty {
            if wordCount(part) < 2, let last = merged.popLast() {
                merged.append(last + " " + part)
            } else {
                merged.append(part)
            }
        }
        if let first = merged.first, wordCount(first) < 2, merged.count > 1 {
            merged[1] = first + " " + merged[1]
            merged.removeFirst()
        }
        return merged.count > 1 ? merged : [fallback]
    }

    private static func strip(_ regex: NSRegularExpression?, from text: String) -> String {
        guard let regex else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
    }

    /// Trims spaces, edge punctuation and a leftover leading "and"/"also"/"then".
    static func tidy(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:")))
        let leading = ["and then ", "and also ", "after that ", "also ", "then ", "next ", "plus ", "and "]
        var changed = true
        while changed {
            changed = false
            for word in leading where t.lowercased().hasPrefix(word) {
                t = String(t.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
        }
        while let last = t.last, ".,;:!?।".contains(last) { t.removeLast() }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
