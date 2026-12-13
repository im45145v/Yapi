import Foundation

/// What the on-device model returns, as a plain value (no FoundationModels
/// types), so the merge rules below stay testable and framework-free.
struct ModelDraft: Equatable, Sendable {
    var title: String
    /// One of: university, work, friends, relationships, inbox
    var folderKey: String
    var people: [String]
    /// -1 = no day mentioned
    var dayOffset: Int
    /// -1 = no time mentioned
    var hour: Int
    var minute: Int
}

/// Combines the deterministic rule parse with the model's draft.
///
/// Rules win where rules are reliable (explicit dates/times, stated durations).
/// The model helps with folder and spotting names, may lightly tidy a title,
/// and is never allowed to invent a time, a duration or a person the user
/// didn't mention.
enum ParseMerger {
    static func merge(rules: ParsedTaskData, draft: ModelDraft, input: String, now: Date = Date()) -> ParsedTaskData {
        var out = rules
        out.source = .onDevice

        // Title: the rules title is the user's own words. The model may only
        // tidy it (same verb, same people, mostly the same words). It may not
        // swap "Email Ashish Malla" for "Respond to email".
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
        if TextRules.acceptsModelTitle(title, rulesTitle: rules.title, people: rules.people) {
            out.title = title.prefix(1).uppercased() + title.dropFirst()
        }

        // Folder: a folder he made himself, found by his own words, stays: the
        // model only knows the default folders. Otherwise the model's choice,
        // unless it said inbox and rules found something. A folder learned
        // from his changes (FolderLearning) arrives as the rules folder, so it
        // is treated exactly like a keyword guess here.
        if FolderCatalog.isOwnFolder(rules.inferredFolder) {
            out.inferredFolder = rules.inferredFolder
        } else if let mapped = folderName(forKey: draft.folderKey), mapped != FolderSeed.inboxName {
            out.inferredFolder = mapped
        } else if rules.inferredFolder == nil {
            out.inferredFolder = nil // unsure → Inbox
        }

        // People: only names that really appear in what the user wrote, in the
        // user's spelling, verbs stripped, one person never split into two.
        out.people = TextRules.uniqueNames(rules.people + draft.people, input: input)

        // Duration: never from the model. A stated duration (rules) is kept;
        // otherwise it stays the quiet default and is not shown as a fact.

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

    /// The folder the model's key points to now: follows his renames, and is
    /// nil for a default folder he removed (rules decide then).
    static func folderName(forKey key: String) -> String? {
        FolderCatalog.name(forModelKey: key)
    }
}
