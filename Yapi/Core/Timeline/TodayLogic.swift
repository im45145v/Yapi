import Foundation

/// Pure rules for what Today lists below the river, so LogicChecks can run
/// them without SwiftUI. Nothing here counts what was missed.
enum TodayLogic {

    // MARK: - Calendar events

    /// The parts of a calendar event these rules read.
    struct EventTime: Equatable {
        let start: Date
        let end: Date
        let isAllDay: Bool
    }

    /// At most this many events show before the rest fold away.
    static let maxListedEvents = 3

    /// Which events the calendar section lists, as positions in `events`
    /// (kept in their order), and the ones folded under "and N more".
    /// On today an event that has already ended is left out; all-day events
    /// always stay. Other days keep every event.
    static func listedEvents(_ events: [EventTime], now: Date, isToday: Bool,
                             cap: Int = maxListedEvents) -> (shown: [Int], more: [Int]) {
        let kept = events.indices.filter { index in
            let event = events[index]
            return !isToday || event.isAllDay || event.end > now
        }
        let limit = max(cap, 0)
        return (Array(kept.prefix(limit)), Array(kept.dropFirst(limit)))
    }

    // MARK: - Any time, while the welcome back card shows

    /// What the "Any time today" section lists. Normally tasks from earlier
    /// days sit first in the open list. While the welcome back card shows,
    /// the card's own tasks are left out (they are already on the card) and
    /// tasks from earlier days move to a closed disclosure instead.
    static func anyTimeSections<T>(slipped: [T], anyTime: [T], id: (T) -> UUID,
                                   returnCardIDs: [UUID], cardShowing: Bool) -> (open: [T], earlierDays: [T]) {
        guard cardShowing else { return (slipped + anyTime, []) }
        let onCard = Set(returnCardIDs)
        return (anyTime.filter { !onCard.contains(id($0)) },
                slipped.filter { !onCard.contains(id($0)) })
    }
}
