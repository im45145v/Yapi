import Foundation
import NaturalLanguage

/// Always-available parser. No network, no model, instant.
/// NSDataDetector for dates, whole-word keywords (then learned words) for folders, NLTagger + light
/// heuristics for people. It is also the deterministic base the on-device model refines.
final class RuleBasedParser: TaskParser {
    var isAvailable: Bool { true }
    var parserName: String { "Quick rules" }

    /// Fixed folders (checks), or nil to use his folders as they are now.
    private let fixedFolders: [FolderSeed]?
    private var folders: [FolderSeed] { fixedFolders ?? FolderCatalog.current }

    init(folders: [FolderSeed]? = nil) {
        self.fixedFolders = folders
    }

    func parse(_ input: String) async throws -> ParsedTaskData {
        parseNow(input)
    }

    /// Synchronous so the capture panel can show chips on every keystroke.
    func parseNow(_ input: String, now: Date = Date()) -> ParsedTaskData {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ParsedTaskData(title: "") }

        var removable: [NSRange] = []

        // 1. Duration first, so "for 2 hours" is never read as "in 2 hours".
        var duration = TextRules.defaultDuration(for: trimmed)
        var durationWasStated = false
        var textForDates = trimmed
        if let stated = TextRules.statedDuration(in: trimmed) {
            duration = TextRules.withBuffer(stated.seconds)
            durationWasStated = true
            removable.append(stated.range)
            textForDates = TextRules.removing(stated.range, from: trimmed)
        }

        // 2. Day and time
        let when = extractWhen(from: textForDates, now: now)
        if let range = when.range { removable.append(range) }

        // 3. Folder (nil = unsure = Inbox). A folder's own words decide first;
        // otherwise what his folder changes taught (FolderLearning), only on a
        // clear lead. Fixed folders (checks) skip the learning so they stay
        // predictable.
        let folder = fixedFolders == nil
            ? FolderLearning.guess(trimmed, folders: folders, votes: FolderLearning.load())
            : TextRules.classifyFolder(trimmed, folders: folders)

        // 4. People
        let people = TextRules.uniqueNames(taggedNames(in: trimmed) + TextRules.heuristicNames(in: trimmed), input: trimmed)

        let title = TextRules.cleanTitle(trimmed, removing: removable)

        var confidence = 0.4
        if folder != nil { confidence += 0.2 }
        if when.day != nil { confidence += 0.15 }

        return ParsedTaskData(
            title: title,
            scheduledDate: when.day,
            scheduledTime: when.time,
            duration: duration,
            durationWasStated: durationWasStated,
            inferredFolder: folder,
            confidence: min(confidence, 0.8),
            people: people,
            source: .rules
        )
    }

    // MARK: - Date & time

    private struct When {
        var day: Date?
        var time: Date?
        var range: NSRange?
    }

    private func extractWhen(from text: String, now: Date) -> When {
        let cal = Calendar.current
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              var date = match.date else {
            // No date found, but "this evening" / "tonight" alone still means today.
            if let part = TextRules.partOfDay(text), let hour = TextRules.hour(forPartOfDay: part) {
                let time = cal.date(bySettingHour: hour, minute: 0, second: 0, of: now)
                return When(day: cal.startOfDay(for: now), time: time, range: nil)
            }
            return When()
        }

        let phrase = TextRules.substring(text, match.range) ?? ""
        let hasClock = TextRules.hasClockTime(phrase)
        let part = TextRules.partOfDay(phrase) ?? TextRules.partOfDay(text)

        if !hasClock, let part, let hour = TextRules.hour(forPartOfDay: part) {
            date = cal.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date
        }

        let hasTime = hasClock || part != nil
        if hasTime {
            // "call mom at 5pm" typed at 9 PM almost certainly means tomorrow.
            if !TextRules.hasDayWords(phrase), date < now.addingTimeInterval(-3600) {
                date = cal.date(byAdding: .day, value: 1, to: date) ?? date
            }
            return When(day: cal.startOfDay(for: date), time: date, range: match.range)
        }
        return When(day: cal.startOfDay(for: date), time: nil, range: match.range)
    }

    // MARK: - People

    private func taggedNames(in text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var names: [String] = []
        let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace, .joinNames]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: options) { tag, range in
            if tag == .personalName {
                names.append(String(text[range]))
            }
            return true
        }
        return names
    }
}
