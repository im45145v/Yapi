import Foundation

/// When opening the menu bar window counts as a new visit.
///
/// A `.window` style MenuBarExtra can keep its content view alive between
/// opens, so SwiftUI's onAppear may fire only on the first one. The menu bar
/// view therefore also listens for its own window becoming key. Both signals
/// can arrive for the same open; a second one within `debounce` seconds of
/// the last counted visit is that same open.
///
/// Foundation only, so LogicChecks can run it.
enum MenuBarVisit {
    static let debounce: TimeInterval = 2

    /// True when this signal is a new open. A clock set back counts as a new
    /// open, so a visit is never stuck uncounted.
    static func isNewOpen(lastCounted: Date?, now: Date, debounce: TimeInterval = debounce) -> Bool {
        guard let lastCounted else { return true }
        let gap = now.timeIntervalSince(lastCounted)
        return gap < 0 || gap >= debounce
    }
}
