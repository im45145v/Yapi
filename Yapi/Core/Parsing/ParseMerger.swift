import Foundation

/// What the on-device model returns, as a plain value (no FoundationModels
/// types), so the merge rules below stay testable and framework-free.
struct ModelDraft: Equatable, Sendable {
    var title: String
    /// One of: university, work, friends, relationships, inbox
    var folderKey: String
    var people: [String]
    var estimatedMinutes: Int
    /// -1 = no day mentioned
    var dayOffset: Int
    /// -1 = no time mentioned
    var hour: Int
    var minute: Int
}

/// Combines the deterministic rule parse with the model's draft.
///
/// Rules win where rules are reliable (explicit dates/times, stated durations).
/// The model wins where it is better (clean titles, folder, people, realistic
/// durations), and is never allowed to invent a time or a person the user
/// didn't mention.
enum ParseMerger {
    static func merge(rules: ParsedTaskData, draft: ModelDraft, input: String, now: Date = Date()) -> ParsedTaskData {
        var out = rules
        out.source = .onDevice

        // Title: prefer the model's cleaner version, if it's sane.
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
        if !title.isEmpty, title.count <= 140 {
            out.title = title.prefix(1).uppercased() + title.dropFirst()
        }

        // Folder: model choice unless it said inbox and rules found something.
        if let mapped = folderName(forKey: draft.folderKey), mapped != FolderSeed.inboxName {
            out.inferredFolder = mapped
        } else if rules.inferredFolder == nil {
            out.inferredFolder = nil // unsure → Inbox
        }

        // People: only names that really appear in what the user wrote.
        let lowered = input.lowercased()
        let grounded = draft.people.filter { name in
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return n.count >= 2 && lowered.contains(n.lowercased())
        }
        out.people = TextRules.uniqueNames(rules.people + grounded)

        // Duration: a stated duration always wins; otherwise the model's estimate (+ buffer).
        if !rules.durationWasStated, (5...480).contains(draft.estimatedMinutes) {
            out.duration = TextRules.withBuffer(TimeInterval(draft.estimatedMinutes * 60))
        }

        // Day/time: rules (NSDataDetector) win. The model only fills a gap, and
        // only if the user actually used time words.
        if rules.scheduledDate == nil, rules.scheduledTime == nil, TextRules.mentionsTime(input) {
            let cal = Calendar.current
            let today = cal.startOfDay(for: now)
            if draft.dayOffset >= 0 || draft.hour >= 0 {
                let offset = max(0, draft.dayOffset)
                let day = cal.date(byAdding: .day, value: offset, to: today) ?? today
                out.scheduledDate = day
                if (0...23).contains(draft.hour) {
                    let minute = (0...59).contains(draft.minute) ? draft.minute : 0
                    out.scheduledTime = cal.date(bySettingHour: draft.hour, minute: minute, second: 0, of: day)
                }
            }
        }

        out.confidence = max(rules.confidence, 0.85)
        return out
    }

    static func folderName(forKey key: String) -> String? {
        switch key.lowercased() {
        case "university": return "University"
        case "work": return "Work"
        case "friends": return "Friends"
        case "relationships": return "Relationships"
        case "inbox": return FolderSeed.inboxName
        default: return nil
        }
    }
}
