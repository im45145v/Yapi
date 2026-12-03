import Foundation

/// "Easy to leave": if the bar closes with words not yet saved (Esc, a click
/// elsewhere, the hotkey again), the words are parked here for a short while.
/// Next time the bar opens it offers them in one dismissible line. It never
/// fills them in by itself and never asks anything on close.
///
/// Local only (UserDefaults on this Mac). Forgotten after `keepFor`.
enum CaptureDraft {
    static let textKey = "yapi.capture.draftText"
    static let dateKey = "yapi.capture.draftDate"
    static let keepFor: TimeInterval = 15 * 60

    static func park(_ text: String, defaults: UserDefaults = .standard, now: Date = Date()) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        defaults.set(trimmed, forKey: textKey)
        defaults.set(now, forKey: dateKey)
    }

    /// The parked words if they're recent enough; clears stale ones.
    static func recent(defaults: UserDefaults = .standard, now: Date = Date()) -> String? {
        guard let text = defaults.string(forKey: textKey),
              let at = defaults.object(forKey: dateKey) as? Date else { return nil }
        guard now.timeIntervalSince(at) <= keepFor, now >= at else {
            clear(defaults: defaults)
            return nil
        }
        return text
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: textKey)
        defaults.removeObject(forKey: dateKey)
    }
}
