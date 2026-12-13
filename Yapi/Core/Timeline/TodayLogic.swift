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

    /// True when no event with a time is still to come or running on the day
    /// shown, so "Nothing with a time today" may show. Built from the events
    /// the calendar section lists (ended ones are gone on today); all-day
    /// events have no time, so they never count.
    static func noTimedEventsListed(_ events: [EventTime], now: Date, isToday: Bool) -> Bool {
        let lists = listedEvents(events, now: now, isToday: isToday)
        return !(lists.shown + lists.more).contains { !events[$0].isAllDay }
    }

    // MARK: - Scrolling to Now

    /// What moved Today: the page opened, Back to today, a day arrow in the
    /// header, or the welcome back card coming or going.
    enum ScrollTrigger: Equatable {
        case opened, backToToday, dayArrow, cardShown, cardClosed
    }

    /// Where Today scrolls: nowhere, the top of the page, or the Now line.
    enum ScrollTarget: Equatable {
        case stay, top, now
    }

    /// Where the Now line sits in the window after a scroll: a quarter down,
    /// so the header and a block or two above it stay in view.
    static let nowLineAnchorY: Double = 0.25

    /// Today scrolls only on today. A day arrow never scrolls, so the header
    /// stays under the pointer. A welcome back card that appears is brought
    /// into view at the top. The Now line is scrolled to only when earlier
    /// blocks sit above it and neither the card nor the first thing shows;
    /// otherwise the page opens as it is, or goes back to the top after Back
    /// to today or Continue.
    static func scrollTarget(_ trigger: ScrollTrigger, viewingToday: Bool, cardShowing: Bool,
                             firstThingShowing: Bool, hasEarlierBlocks: Bool) -> ScrollTarget {
        guard viewingToday else { return .stay }
        switch trigger {
        case .dayArrow: return .stay
        case .cardShown: return .top
        case .opened, .backToToday, .cardClosed: break
        }
        if cardShowing || firstThingShowing || !hasEarlierBlocks {
            return trigger == .opened ? .stay : .top
        }
        return .now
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
