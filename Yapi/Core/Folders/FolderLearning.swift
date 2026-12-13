import Foundation

/// Corrections teach the folder guess, on this Mac only.
///
/// When he puts a task in another folder than the one Yapi guessed (the
/// folder chip in capture, or "Move to folder" on a task later), each
/// meaningful word of its title gets one vote for the folder he chose. Next
/// time, when no folder word in the text decides, those votes may suggest a
/// folder. Only a clear lead counts (at least `minVotes`, and at least
/// `leadFactor` times the runner up). It stays a soft guess on the chip, like
/// any other.
///
/// Stored as JSON text in UserDefaults (`defaultsKey`): word -> [folder key:
/// votes]. A folder key is "m:" + the model key for a default folder (kept
/// through renames) or "n:" + the lowercased name for one he made. Keys of
/// folders that are gone are ignored. At most `maxWords` words: the least used
/// go first. Plain text, so it travels with a backup like other settings.
///
/// Foundation only, so LogicChecks can run it.
enum FolderLearning {
    typealias Votes = [String: [String: Int]]

    static let defaultsKey = "yapi.folderLearning.v1"
    static let maxWords = 500
    static let minVotes = 2
    static let leadFactor = 2
    static let minWordLength = 3
    static let maxWordLength = 30

    /// Words that say nothing about where a task belongs: little words, time
    /// words (the rules read those separately) and common filler.
    static let stopWords: Set<String> = [
        "the", "and", "for", "with", "from", "into", "onto", "about", "after", "before", "around", "over", "under",
        "this", "that", "these", "those", "then", "than", "there", "here", "what", "when", "where", "which", "who",
        "why", "how", "some", "any", "all", "each", "every", "more", "most", "much", "many", "few", "just", "only",
        "also", "very", "too", "not", "but", "yet", "out", "off", "back", "again", "still", "even", "really",
        "you", "your", "yours", "our", "ours", "their", "theirs", "them", "they", "his", "her", "hers", "him",
        "she", "its", "mine", "myself", "are", "was", "were", "been", "being", "have", "has", "had", "does",
        "did", "doing", "can", "could", "will", "would", "may", "might", "must", "shall", "need", "needs",
        "want", "wants", "get", "got", "gets", "make", "makes", "let", "lets", "thing", "things", "stuff",
        "something", "anything", "remind", "reminder", "remember", "please", "maybe", "try", "start", "finish",
        "don", "doesn", "didn", "isn", "aren", "wasn", "weren", "won", "couldn", "wouldn", "haven", "hasn",
        "hadn", "dont", "cant", "wont", "today", "tonight", "tomorrow", "yesterday", "now", "later", "soon",
        "morning", "afternoon", "evening", "night", "noon", "midnight", "week", "weekend", "weekly", "month",
        "monthly", "year", "day", "days", "daily", "next", "last", "monday", "tuesday", "wednesday", "thursday",
        "friday", "saturday", "sunday", "mon", "tue", "tues", "wed", "thu", "thurs", "fri", "sat", "sun",
        "hour", "hours", "min", "mins", "minute", "minutes", "sec", "secs", "half", "quarter", "once", "twice"
    ]

    // MARK: - Folder keys

    /// The stable key votes are stored under.
    static func key(for folder: FolderSeed) -> String {
        if let model = folder.modelKey, !model.isEmpty { return "m:" + model.lowercased() }
        return "n:" + folder.name.lowercased()
    }

    /// Key of the folder with this name now (nil name = Inbox). Nil when no
    /// such folder exists.
    static func key(forName name: String?, folders: [FolderSeed]) -> String? {
        let wanted = name ?? FolderSeed.inboxName
        guard let folder = folders.first(where: { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }) else { return nil }
        return key(for: folder)
    }

    // MARK: - Words

    /// The words of a title that can teach: lowercased, punctuation gone, no
    /// numbers, no stop words, no words shorter than `minWordLength`, and no
    /// word that is already one of a folder's own words (those decide anyway).
    /// Each word once, in order.
    static func words(_ text: String, folders: [FolderSeed]) -> [String] {
        let explicit = Set(folders.flatMap { $0.keywords }.map { $0.lowercased() })
        var seen = Set<String>()
        var out: [String] = []
        for part in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let word = String(part)
            guard word.count >= minWordLength, word.count <= maxWordLength,
                  !word.contains(where: { $0.isNumber }),
                  !stopWords.contains(word), !explicit.contains(word),
                  !seen.contains(word) else { continue }
            seen.insert(word)
            out.append(word)
        }
        return out
    }

    // MARK: - Learning

    /// One correction: every meaningful word of `title` gets a vote for
    /// `folder` (nil = Inbox). Unchanged when the folder doesn't exist or the
    /// title has no meaningful words. Pruned to `cap` words.
    static func record(title: String, folder: String?, folders: [FolderSeed], into votes: Votes, cap: Int = maxWords) -> Votes {
        guard let folderKey = key(forName: folder, folders: folders) else { return votes }
        let taught = words(title, folders: folders)
        guard !taught.isEmpty else { return votes }
        var out = votes
        for word in taught {
            out[word, default: [:]][folderKey, default: 0] += 1
        }
        return pruned(out, cap: cap, keeping: Set(taught))
    }

    /// At most `cap` words. The least used words go first (fewest votes in
    /// all; ties by word, so it's predictable). Words in `keeping` (the ones
    /// just taught) go last.
    static func pruned(_ votes: Votes, cap: Int = maxWords, keeping: Set<String> = []) -> Votes {
        guard votes.count > cap else { return votes }
        let order = votes.keys.sorted { a, b in
            let keepA = keeping.contains(a), keepB = keeping.contains(b)
            if keepA != keepB { return !keepA }
            let totalA = total(votes[a]), totalB = total(votes[b])
            if totalA != totalB { return totalA < totalB }
            return a < b
        }
        var out = votes
        for word in order.prefix(votes.count - max(0, cap)) {
            out.removeValue(forKey: word)
        }
        return out
    }

    static func total(_ counts: [String: Int]?) -> Int {
        (counts ?? [:]).values.reduce(0) { $0 + max(0, $1) }
    }

    // MARK: - Suggesting

    /// The folder the votes point to for this text, or nil. Only folders that
    /// exist now count. Needs at least `minVotes` and a clear lead
    /// (`leadFactor` times the runner up). A lead for Inbox suggests nothing.
    static func suggest(_ text: String, folders: [FolderSeed], votes: Votes) -> String? {
        guard !votes.isEmpty else { return nil }
        var known: [String: String] = [:]
        for folder in folders {
            let folderKey = key(for: folder)
            if known[folderKey] == nil { known[folderKey] = folder.name }
        }
        var totals: [String: Int] = [:]
        for word in words(text, folders: folders) {
            for (folderKey, count) in votes[word] ?? [:] where count > 0 && known[folderKey] != nil {
                totals[folderKey, default: 0] += count
            }
        }
        let ranked = totals.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        guard let top = ranked.first, top.value >= minVotes else { return nil }
        let runnerUp = ranked.count > 1 ? ranked[1].value : 0
        guard top.value > runnerUp, top.value >= leadFactor * runnerUp else { return nil }
        guard let name = known[top.key], name.caseInsensitiveCompare(FolderSeed.inboxName) != .orderedSame else { return nil }
        return name
    }

    /// The rule guess: a folder's own words first, then what he taught.
    static func guess(_ text: String, folders: [FolderSeed], votes: Votes) -> String? {
        TextRules.classifyFolder(text, folders: folders) ?? suggest(text, folders: folders, votes: votes)
    }

    // MARK: - Folder changes

    /// His own folder got a new name: its votes follow it.
    static func renamed(_ votes: Votes, from oldKey: String, to newKey: String) -> Votes {
        guard oldKey != newKey else { return votes }
        var out: Votes = [:]
        for (word, counts) in votes {
            var next = counts
            if let moved = next.removeValue(forKey: oldKey) {
                next[newKey, default: 0] += moved
            }
            out[word] = next
        }
        return out
    }

    /// A folder is gone: drop its votes, and words left with none.
    static func removing(_ votes: Votes, key folderKey: String) -> Votes {
        var out: Votes = [:]
        for (word, counts) in votes {
            var next = counts
            next.removeValue(forKey: folderKey)
            if !next.isEmpty { out[word] = next }
        }
        return out
    }

    // MARK: - Storage

    static func encode(_ votes: Votes) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(votes), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    /// Empty for missing or unreadable text, never a crash.
    static func decode(_ text: String?) -> Votes {
        guard let text, let data = text.data(using: .utf8),
              let votes = try? JSONDecoder().decode(Votes.self, from: data) else { return [:] }
        return votes
    }

    private static let cacheLock = NSLock()
    private static var cachedText: String?
    private static var cachedVotes: Votes = [:]

    /// The parser reads this on every keystroke, so the last decode is kept.
    static func load(defaults: UserDefaults = .standard) -> Votes {
        let text = defaults.string(forKey: defaultsKey)
        cacheLock.lock(); defer { cacheLock.unlock() }
        if text == cachedText { return cachedVotes }
        let votes = decode(text)
        cachedText = text
        cachedVotes = votes
        return votes
    }

    static func save(_ votes: Votes, defaults: UserDefaults = .standard) {
        if votes.isEmpty {
            defaults.removeObject(forKey: defaultsKey)
        } else {
            defaults.set(encode(votes), forKey: defaultsKey)
        }
    }

    /// He put a task titled `title` in `chosen` (nil = Inbox) instead of
    /// `guessed`. Learns only when the two differ.
    static func learn(title: String, chosen: String?, guessed: String?, folders: [FolderSeed], defaults: UserDefaults = .standard) {
        let a = chosen ?? FolderSeed.inboxName, b = guessed ?? FolderSeed.inboxName
        guard a.caseInsensitiveCompare(b) != .orderedSame else { return }
        let before = load(defaults: defaults)
        let after = record(title: title, folder: chosen, folders: folders, into: before)
        if after != before { save(after, defaults: defaults) }
    }

    static func folderRenamed(from oldKey: String, to newKey: String, defaults: UserDefaults = .standard) {
        let before = load(defaults: defaults)
        let after = renamed(before, from: oldKey, to: newKey)
        if after != before { save(after, defaults: defaults) }
    }

    static func folderRemoved(key folderKey: String, defaults: UserDefaults = .standard) {
        let before = load(defaults: defaults)
        let after = removing(before, key: folderKey)
        if after != before { save(after, defaults: defaults) }
    }

    /// "Forget what it learned".
    static func forget(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }

    static func learnedCount(defaults: UserDefaults = .standard) -> Int {
        load(defaults: defaults).count
    }

    /// The Settings line for `count` learned words.
    static func summary(count: Int) -> String {
        switch count {
        case 0: return Copy.folderLearningNone
        case 1: return Copy.folderLearningOneWord
        default: return String(format: Copy.folderLearningWords, count)
        }
    }
}
