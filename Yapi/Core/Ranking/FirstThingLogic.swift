import Foundation

/// Tomorrow's first thing: picked the evening before, shown first the next
/// day. Starting costs more than continuing, and a cue placed where you act
/// beats remembering at a time (research brief §1.2 and §1.3), so the choice
/// is made calmly the night before and waits in the menu bar and Today.
///
/// Plain Foundation so LogicChecks can run it on any machine. Nothing here
/// reads the clock: every function takes `now` and a `Calendar`.
/// Opt-in (off by default). No notification, no window opens by itself, and
/// nothing ever mentions a pick that was not done; it just clears.
///
/// Days are stored as "yyyy-MM-dd" in the given calendar (see `dayString`).
///
/// Around midnight: 00:00 up to (not including) 04:00 still counts as
/// "tonight" for the previous day. So a pick made at 00:30 on the 9th is for
/// the 9th (the same calendar day), exactly like a pick made at 21:00 on the
/// 8th. The evening row can show in that late window too.
enum FirstThingLogic {
    static let enabledKey = "yapi.firstThing.enabled"
    static let eveningHourKey = "yapi.firstThing.eveningHour"
    static let taskIDKey = "yapi.firstThing.taskID"
    static let forDayKey = "yapi.firstThing.forDay"
    /// The evening (as a day string) on which "Not now" was pressed.
    static let dismissedKey = "yapi.firstThing.dismissedEvening"

    static let defaultEveningHour = 20
    /// The hours offered in Settings (5 PM to 11 PM).
    static let eveningHours: ClosedRange<Int> = 17...23
    /// Before this hour, it is still the previous evening.
    static let lateNightEndHour = 4
    /// The evening row never offers more than this.
    static let maxSuggestions = 3

    /// "yyyy-MM-dd" for the calendar day of `date`. Zero padded, so two of
    /// these compare correctly as plain strings.
    static func dayString(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// A stored hour, kept inside the hours Settings offers.
    static func clampedHour(_ hour: Int) -> Int {
        Swift.min(Swift.max(hour, eveningHours.lowerBound), eveningHours.upperBound)
    }

    /// True from 00:00 up to 04:00, which still belongs to the evening before.
    static func isLateNight(_ now: Date, calendar: Calendar) -> Bool {
        calendar.component(.hour, from: now) < lateNightEndHour
    }

    /// The start of the day whose evening `now` belongs to: today, or
    /// yesterday between 00:00 and 04:00.
    static func eveningDay(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        guard isLateNight(now, calendar: calendar) else { return today }
        return calendar.date(byAdding: .day, value: -1, to: today) ?? today
    }

    /// The evening `now` belongs to, as a day string (stored on "Not now").
    static func eveningString(now: Date, calendar: Calendar) -> String {
        dayString(eveningDay(now: now, calendar: calendar), calendar: calendar)
    }

    /// The day a pick made at `now` is for: the day after the evening it
    /// belongs to. 21:00 on the 8th and 00:30 on the 9th both give the 9th.
    static func pickDay(now: Date, calendar: Calendar) -> Date {
        let evening = eveningDay(now: now, calendar: calendar)
        return calendar.date(byAdding: .day, value: 1, to: evening) ?? evening
    }

    /// `pickDay` as a day string (what is stored for a pick).
    static func pickDayString(now: Date, calendar: Calendar) -> String {
        dayString(pickDay(now: now, calendar: calendar), calendar: calendar)
    }

    /// Whether the quiet evening row shows: turned on, the evening hour has
    /// come (or it is still late night), nothing picked for tomorrow yet, and
    /// "Not now" was not pressed this evening.
    static func shouldShowEveningRow(enabled: Bool, eveningHour: Int, pickedForDay: String?, dismissedEvening: String?, now: Date, calendar: Calendar) -> Bool {
        guard enabled else { return false }
        let hour = calendar.component(.hour, from: now)
        let inEvening = hour >= clampedHour(eveningHour) || hour < lateNightEndHour
        guard inEvening else { return false }
        if let pickedForDay, pickedForDay == pickDayString(now: now, calendar: calendar) { return false }
        if let dismissedEvening, dismissedEvening == eveningString(now: now, calendar: calendar) { return false }
        return true
    }

    /// A stored pick shows when it is for today (from midnight) and the task
    /// is still open. Nothing shows for a pick that was not done.
    static func isPickActive(forDay: String?, taskIsOpen: Bool, now: Date, calendar: Calendar) -> Bool {
        guard taskIsOpen, let forDay, !forDay.isEmpty else { return false }
        return forDay == dayString(now, calendar: calendar)
    }

    /// When a stored pick quietly clears: its day has passed, or the task is
    /// done (or gone). A pick for tomorrow with an open task stays.
    static func shouldClear(forDay: String?, hasTaskID: Bool, taskIsOpen: Bool, now: Date, calendar: Calendar) -> Bool {
        guard let forDay, !forDay.isEmpty else { return hasTaskID }
        if forDay < dayString(now, calendar: calendar) { return true }
        return !taskIsOpen
    }

    /// Up to `limit` task ids to offer, best first, using the return ranking
    /// (real deadlines, then people waiting, then recently touched).
    /// Completed tasks are never offered.
    static func suggestions(_ choices: [FirstThingChoice], max limit: Int = FirstThingLogic.maxSuggestions) -> [UUID] {
        let open = choices.filter { !$0.completed }.map(\.candidate)
        return ReturnLogic.top(open, max: limit).map(\.id)
    }
}

/// One task the evening row might offer.
struct FirstThingChoice: Equatable {
    var candidate: ReturnCandidate
    var completed: Bool
}
