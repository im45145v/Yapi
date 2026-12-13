import Foundation

/// Pure choices for the "saved tasks could not be opened" message at launch.
/// Nothing here touches the store: it only picks what to show.
///
/// Foundation only, so LogicChecks can run it.
enum StoreFailureLogic {
    /// What "Show the file" selects in Finder: the store file when it is
    /// there, otherwise the nearest folder above it that exists. Selecting
    /// an item opens its folder, so he lands where the store lives.
    static func itemToReveal(storePath: String, exists: (String) -> Bool) -> String {
        var candidate = storePath
        if candidate.isEmpty { return "/" }
        // A path has only so many parts; the bound keeps a strange one from looping.
        for _ in 0..<256 {
            if exists(candidate) { return candidate }
            let parent = (candidate as NSString).deletingLastPathComponent
            if parent.isEmpty || parent == candidate { break }
            candidate = parent
        }
        return exists(candidate) ? candidate : "/"
    }

    /// The small details line he can copy and send: the error's own
    /// description, then the fuller debug text when it adds something.
    /// Long text is cut so the message stays small.
    static func details(localized: String, debug: String, limit: Int = 800) -> String {
        let first = localized.trimmingCharacters(in: .whitespacesAndNewlines)
        let second = debug.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = first
        if !second.isEmpty, !first.contains(second) {
            text = first.isEmpty ? second : first + "\n" + second
        }
        guard limit > 3, text.count > limit else { return text }
        return String(text.prefix(limit - 3)) + "..."
    }
}
