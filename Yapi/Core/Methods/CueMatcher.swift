import Foundation

/// Turns a When / I'll plan into an app cue: "When I open Xcode, I'll ..."
/// becomes "nudge me when Xcode comes to the front". Cue-based reminders are
/// easier to act on than clock-based ones (docs research 1.2).
/// Pure Foundation, so LogicChecks can run it on Linux too.
enum CueMatcher {

    /// Single-word verbs that start an app cue ("open", "start", "launch").
    static let openVerbs: Set<String> = [
        "open", "opens", "opening", "opened",
        "start", "starts", "starting", "started",
        "launch", "launches", "launching", "launched"
    ]

    /// Verbs that need "to" after them ("switch to Slack").
    static let switchVerbs: Set<String> = ["switch", "switches", "switching", "switched"]

    /// Words dropped from the thing being opened: "my", "the", "app".
    static let fillerWords: Set<String> = [
        "my", "the", "a", "an", "up", "app", "apps", "application", "program"
    ]

    /// Words that end the thing being opened ("my laptop after lunch").
    static let boundaryWords: Set<String> = [
        "and", "after", "before", "then", "when", "while", "once", "or", "so",
        "at", "in", "on", "for", "with", "to", "from", "by", "until", "till"
    ]

    /// Lowercased whole words, split on anything that is not a letter or digit.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map(String.init)
    }

    /// The app a cue names, from the given app names, or nil.
    /// Recognises "open / start / launch / switch to X" (also "I open X"),
    /// drops filler like "my", "the", "app", and matches whole words,
    /// ignoring case. "I open my laptop after lunch" names no app.
    static func appCue(fromCue cue: String, installedApps: [String]) -> String? {
        let tokens = words(cue)
        guard !tokens.isEmpty else { return nil }
        let apps: [(name: String, words: [String])] = installedApps
            .map { (name: $0, words: Self.words($0)) }
            .filter { !$0.words.isEmpty }
        guard !apps.isEmpty else { return nil }

        var i = 0
        while i < tokens.count {
            var objectStart: Int?
            if openVerbs.contains(tokens[i]) {
                objectStart = i + 1
            } else if switchVerbs.contains(tokens[i]), i + 1 < tokens.count, tokens[i + 1] == "to" {
                objectStart = i + 2
            } else if switchVerbs.contains(tokens[i]), i + 2 < tokens.count,
                      tokens[i + 1] == "over", tokens[i + 2] == "to" {
                objectStart = i + 3
            }
            if let start = objectStart {
                let object = objectWords(tokens, from: start)
                if let match = bestMatch(object: object, apps: apps) { return match }
            }
            i += 1
        }
        return nil
    }

    /// The words after the verb, up to a boundary word, without filler.
    static func objectWords(_ tokens: [String], from start: Int) -> [String] {
        var result: [String] = []
        var j = start
        while j < tokens.count {
            let w = tokens[j]
            if boundaryWords.contains(w) { break }
            if !fillerWords.contains(w) { result.append(w) }
            j += 1
        }
        return result
    }

    /// An app whose whole name sits in the object wins ("Xcode project" names
    /// Xcode), longest name first. Otherwise the object may be part of an
    /// app's name ("Chrome" for "Google Chrome").
    static func bestMatch(object: [String], apps: [(name: String, words: [String])]) -> String? {
        guard !object.isEmpty else { return nil }
        let full = apps.filter { Self.contains(object, $0.words) }
        if let best = full.max(by: { $0.words.count < $1.words.count }) { return best.name }
        let partial = apps.filter { Self.contains($0.words, object) }
        if let best = partial.min(by: { $0.words.count < $1.words.count }) { return best.name }
        return nil
    }

    /// True when `part` appears in `whole` as consecutive whole words.
    static func contains(_ whole: [String], _ part: [String]) -> Bool {
        guard !part.isEmpty, part.count <= whole.count else { return false }
        for start in 0...(whole.count - part.count) where Array(whole[start..<(start + part.count)]) == part {
            return true
        }
        return false
    }

    // MARK: - When to nudge

    /// At most once per task per day, and never in quiet hours.
    /// Quiet hours use the same rule as Gentle reminders (they can wrap midnight).
    static func shouldNudge(
        taskID: UUID,
        firedToday: Set<UUID>,
        now: Date,
        quietStartHour: Int,
        quietEndHour: Int,
        calendar: Calendar = .current
    ) -> Bool {
        guard !firedToday.contains(taskID) else { return false }
        let limits = MethodsLogic.ReminderLimits(
            maxPerDay: Int.max,
            quietStartHour: quietStartHour,
            quietEndHour: quietEndHour
        )
        return !limits.isQuiet(hour: calendar.component(.hour, from: now))
    }

    /// "2026-12-13": the day a fired-today list belongs to.
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return pad(c.year ?? 0, 4) + "-" + pad(c.month ?? 0, 2) + "-" + pad(c.day ?? 0, 2)
    }

    /// The tasks already nudged today, from what was stored. A list kept for
    /// another day counts as empty.
    static func firedToday(storedDay: String?, storedIDs: [String], today: String) -> Set<UUID> {
        guard storedDay == today else { return [] }
        return Set(storedIDs.compactMap { UUID(uuidString: $0) })
    }
}
