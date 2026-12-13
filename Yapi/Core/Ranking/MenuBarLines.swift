import Foundation

/// Which task lines the menu bar window's card shows, and in which order.
/// The bar stays compact: never more than three lines, and a task is named
/// once. Everything left out here is still in Today; nothing is hidden for
/// good and nothing is changed.
///
/// Plain Foundation so LogicChecks can run it. It takes ids and flags, never
/// SwiftData objects, and reads no clock.
///
/// The order:
/// 1. The first that applies: a running focus session, the timed task
///    happening now, today's first thing (with its tiny step), an any time task.
/// 2. Today's first thing, when it is not already line 1 (no tiny step).
/// 3. Whichever of Get ready and Next comes sooner (a tie keeps the task).
enum MenuBarLines {
    static let maxLines = 3

    enum Kind: Hashable {
        /// The running focus session.
        case focus
        /// The timed task happening now.
        case now
        /// Today's first thing. `tinyStep` only on line 1; `isNow` when it is
        /// also the timed task happening now (then it shows time left).
        case firstThing(tinyStep: Bool, isNow: Bool)
        /// One untimed task for today, only when there is no first thing line.
        case anyTime
        /// The get ready line for the next calendar event.
        case getReady
        /// The next timed task.
        case next
    }

    /// What the window knows right now, as plain values.
    struct Input: Equatable {
        var focusRunning = false
        /// The task the running session is on, if any.
        var focusTaskID: UUID?
        /// The timed task happening now.
        var nowID: UUID?
        /// Today's first thing (already checked as active).
        var firstThingID: UUID?
        /// The first thing has a tiny step not yet done.
        var firstThingHasTinyStep = false
        /// The untimed task the window would offer as Any time.
        var anyTimeID: UUID?
        var nextID: UUID?
        var nextStart: Date?
        /// When the get ready line counts down to (GetReadyLogic.Anchor.target).
        var getReadyTarget: Date?
        /// The evening row for tomorrow's first thing is showing. It changes
        /// no line: the row is folded to its title and names no task, so
        /// today's first thing keeps its line (hiding it left the task shown
        /// nowhere, since Any time skips it).
        var eveningRowShowing = false
    }

    static func pick(_ input: Input) -> [Kind] {
        var lines: [Kind] = []
        var named: Set<UUID> = []

        // Today's first thing, unless the running session is already on it
        // (that session names it). The evening row does not hide it.
        var first: UUID? = input.firstThingID
        if input.focusRunning, let id = first, id == input.focusTaskID { first = nil }

        // Line 1.
        if input.focusRunning {
            lines.append(.focus)
            if let id = input.focusTaskID { named.insert(id) }
        } else if let now = input.nowID {
            if now == first {
                lines.append(.firstThing(tinyStep: input.firstThingHasTinyStep, isNow: true))
            } else {
                lines.append(.now)
            }
            named.insert(now)
        } else if let id = first {
            lines.append(.firstThing(tinyStep: input.firstThingHasTinyStep, isNow: false))
            named.insert(id)
        } else if let id = input.anyTimeID {
            lines.append(.anyTime)
            named.insert(id)
        }

        // Line 2: the first thing, when line 1 is something else.
        if let id = first, !named.contains(id) {
            lines.append(.firstThing(tinyStep: false, isNow: false))
            named.insert(id)
        }

        // Line 3: only the sooner of Get ready and Next.
        let next: UUID? = input.nextID.flatMap { named.contains($0) ? nil : $0 }
        let nextStart: Date? = next == nil ? nil : input.nextStart
        if let target = input.getReadyTarget {
            if next != nil && !GetReadyLogic.goesBeforeNext(target: target, nextStart: nextStart) {
                lines.append(.next)
            } else {
                lines.append(.getReady)
            }
        } else if next != nil {
            lines.append(.next)
        }

        return Array(lines.prefix(maxLines))
    }
}
