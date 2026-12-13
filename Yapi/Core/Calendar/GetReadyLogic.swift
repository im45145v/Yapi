import Foundation

/// Pure rules for the "Get ready" line in the menu bar window: one quiet
/// anchor for the next timed calendar event today. The alarm is for the
/// action (get ready, leave), not the event, so it counts down to the
/// get-ready point first, then to the start (research brief 1.1).
/// Foundation only, checked in LogicChecks.
enum GetReadyLogic {
    static let enabledKey = "yapi.getReady.enabled"
    static let minutesKey = "yapi.getReady.minutes"
    static let defaultMinutes = 10
    static let minuteChoices = [5, 10, 15, 20, 30]
    /// Only events starting within this window get a line.
    static let defaultHorizon: TimeInterval = 2 * 3600

    /// A calendar event reduced to what the rule needs.
    struct Event: Equatable {
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
    }

    /// Whole minutes, rounded down. Zero means under a minute.
    enum Phase: Equatable {
        /// Before the get-ready point: minutes until it.
        case getReady(minutes: Int)
        /// From the get-ready point until the start: minutes until the start.
        case startsSoon(minutes: Int)
    }

    struct Anchor: Equatable {
        let event: Event
        let phase: Phase
        /// The moment this line counts down to: the get-ready point or the start.
        let target: Date
    }

    /// The next timed event that starts later today and within the horizon,
    /// and where it stands. Nil for all-day events, events that have already
    /// started, events beyond the horizon and events on another day.
    static func anchor(now: Date, events: [Event], getReadyMinutes: Int,
                       horizon: TimeInterval = defaultHorizon,
                       calendar: Calendar = .current) -> Anchor? {
        let candidates = events.filter { e in
            !e.isAllDay
                && e.start > now
                && e.start.timeIntervalSince(now) <= horizon
                && calendar.isDate(e.start, inSameDayAs: now)
        }
        guard let event = candidates.min(by: { a, b in
            a.start != b.start ? a.start < b.start
                : a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }) else { return nil }

        let lead = TimeInterval(max(0, getReadyMinutes) * 60)
        let readyPoint = event.start.addingTimeInterval(-lead)
        // No lead time: there is nothing to get ready for, so count to the start.
        if lead > 0 && now < readyPoint {
            return Anchor(event: event, phase: .getReady(minutes: wholeMinutes(readyPoint.timeIntervalSince(now))), target: readyPoint)
        }
        return Anchor(event: event, phase: .startsSoon(minutes: wholeMinutes(event.start.timeIntervalSince(now))), target: event.start)
    }

    /// Whole minutes, rounded down, never negative.
    static func wholeMinutes(_ seconds: TimeInterval) -> Int {
        max(0, Int((seconds / 60).rounded(.down)))
    }

    /// True when the get-ready line goes above Next: its moment comes first.
    /// With no Next it sits where Next would. A tie keeps the task first.
    static func goesBeforeNext(_ anchor: Anchor, nextStart: Date?) -> Bool {
        goesBeforeNext(target: anchor.target, nextStart: nextStart)
    }

    /// The same rule from the anchor's target alone (MenuBarLines uses it).
    static func goesBeforeNext(target: Date, nextStart: Date?) -> Bool {
        guard let nextStart else { return true }
        return target < nextStart
    }

    /// The one line shown. Never "0m": under a minute uses calmer words.
    static func line(for anchor: Anchor) -> String {
        let title = anchor.event.title
        switch anchor.phase {
        case .getReady(let m):
            return m < 1 ? String(format: Copy.getReadyNowLine, title)
                         : String(format: Copy.getReadyInLine, title, Format.minutes(TimeInterval(m * 60)))
        case .startsSoon(let m):
            return m < 1 ? String(format: Copy.getReadyStartsMomentLine, title)
                         : String(format: Copy.getReadyStartsInLine, title, Format.minutes(TimeInterval(m * 60)))
        }
    }
}
