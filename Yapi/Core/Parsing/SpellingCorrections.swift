import Foundation

/// One "heard → how I spell it" pair. "Mala" → "Malla".
struct SpellingCorrection: Codable, Hashable, Identifiable {
    var heard: String
    var written: String
    var id: String { heard.lowercased() }
}

/// "Spelled your way": a small local list of words speech or typing gets
/// wrong (names, products, jargon) and how Ashish spells them. Applied to the
/// capture text before parsing, so titles and people both come out right.
///
/// - Only whole words/phrases in the list are rewritten. Nothing else is
///   ever "fixed".
/// - Stored in UserDefaults on this Mac. Never synced, never sent.
/// - Starts empty: Yapi doesn't know anyone's name until it is added.
enum SpellingCorrections {
    static let storageKey = "yapi.spelling.corrections"

    static func load(_ defaults: UserDefaults = .standard) -> [SpellingCorrection] {
        guard let data = defaults.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([SpellingCorrection].self, from: data) else { return [] }
        return list
    }

    static func save(_ list: [SpellingCorrection], _ defaults: UserDefaults = .standard) {
        let cleaned = normalized(list)
        if let data = try? JSONEncoder().encode(cleaned) { defaults.set(data, forKey: storageKey) }
    }

    /// Adds or replaces one pair. Ignores empty or no-op pairs.
    static func add(heard: String, written: String, _ defaults: UserDefaults = .standard) {
        var list = load(defaults)
        list.removeAll { $0.heard.caseInsensitiveCompare(heard) == .orderedSame }
        list.append(SpellingCorrection(heard: heard, written: written))
        save(list, defaults)
    }

    static func normalized(_ list: [SpellingCorrection]) -> [SpellingCorrection] {
        var seen = Set<String>()
        var out: [SpellingCorrection] = []
        for item in list {
            let heard = item.heard.trimmingCharacters(in: .whitespacesAndNewlines)
            let written = item.written.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !heard.isEmpty, !written.isEmpty, heard != written else { continue }
            if seen.insert(heard.lowercased()).inserted {
                out.append(SpellingCorrection(heard: heard, written: written))
            }
        }
        return out
    }

    /// Rewrites whole-word matches (case-insensitive) of each `heard` to its
    /// `written` form. Longer phrases first, so "Ashish Mala" beats "Mala".
    /// A word already spelled the written way is left alone ("Malla" is not
    /// touched by a "Mala" rule because whole words must match).
    static func apply(_ list: [SpellingCorrection], to text: String) -> String {
        var result = text
        for item in normalized(list).sorted(by: { $0.heard.count > $1.heard.count }) {
            let escaped = NSRegularExpression.escapedPattern(for: item.heard)
                .replacingOccurrences(of: "\\ ", with: "\\s+")
                .replacingOccurrences(of: " ", with: "\\s+")
            guard let re = try? NSRegularExpression(
                pattern: "(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])",
                options: [.caseInsensitive]
            ) else { continue }
            let template = NSRegularExpression.escapedTemplate(for: item.written)
            result = re.stringByReplacingMatches(in: result, range: NSRange(location: 0, length: (result as NSString).length), withTemplate: template)
        }
        return result
    }

    /// Words worth giving the speech recognizer as hints.
    static func speechHints(_ list: [SpellingCorrection]) -> [String] {
        Array(Set(normalized(list).map(\.written))).sorted()
    }
}
