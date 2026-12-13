import Foundation

/// Pure time math for a focus session: how much is left, how full the
/// draining bar is, and what to do with a session found still open at launch
/// (after a quit or a crash). No SwiftData, no UI, so LogicChecks can run it.
enum FocusClock {
    enum Phase: Equatable {
        case running
        /// Planned time is used up. Shown calmly; the session stays open
        /// until he ends it or adds time.
        case timeUp
    }

    enum Recovery: Equatable {
        /// Still inside the planned time (or just past it): pick it back up.
        case resume
        /// Too long ago to still be running: close it, credited with this
        /// many seconds (never more than planned, never negative).
        case close(actualSeconds: TimeInterval)
    }

    /// How long past the planned end a session found at launch still counts
    /// as running. After that it is closed quietly.
    static let defaultGrace: TimeInterval = 15 * 60

    /// Seconds left, between 0 and planned. A start in the future (clock
    /// change) counts as not started yet, so the full planned time is left.
    static func remaining(start: Date, planned: TimeInterval, now: Date) -> TimeInterval {
        let total = max(0, planned)
        let elapsed = max(0, now.timeIntervalSince(start))
        return min(total, max(0, total - elapsed))
    }

    /// Share of the planned time still left, 0...1. 1 is a full bar.
    static func fraction(start: Date, planned: TimeInterval, now: Date) -> Double {
        guard planned > 0 else { return 0 }
        return min(1, max(0, remaining(start: start, planned: planned, now: now) / planned))
    }

    static func phase(start: Date, planned: TimeInterval, now: Date) -> Phase {
        remaining(start: start, planned: planned, now: now) > 0 ? .running : .timeUp
    }

    /// Whole minutes left, rounded up, so the last 30 seconds read "1m left".
    static func minutesLeft(start: Date, planned: TimeInterval, now: Date) -> Int {
        Int((remaining(start: start, planned: planned, now: now) / 60).rounded(.up))
    }

    /// Time credited to a session nobody ended: what passed, capped at the
    /// plan, and never below zero.
    static func creditedSeconds(start: Date, planned: TimeInterval, now: Date) -> TimeInterval {
        max(0, min(now.timeIntervalSince(start), max(0, planned)))
    }

    /// Same, for a session found open at launch. When Yapi quit normally
    /// (quitAt after the start) the session can't have run past the quit, so
    /// only the time up to the quit counts. With no quit time, or one from
    /// before the session (a crash), the time up to now counts as before.
    static func creditedSeconds(start: Date, planned: TimeInterval, now: Date, quitAt: Date?) -> TimeInterval {
        guard let quitAt, quitAt > start else {
            return creditedSeconds(start: start, planned: planned, now: now)
        }
        return creditedSeconds(start: start, planned: planned, now: min(quitAt, now))
    }

    /// New planned length after "+5": the extra time counts from now when
    /// the plan is already used up, so +5 always gives five real minutes.
    static func extended(start: Date, planned: TimeInterval, now: Date, by extra: TimeInterval) -> TimeInterval {
        max(max(0, planned), now.timeIntervalSince(start)) + max(0, extra)
    }

    /// A session found open at launch: resume it while it could still be
    /// running, otherwise close it with the time it is credited.
    static func recover(start: Date, planned: TimeInterval, now: Date, grace: TimeInterval = defaultGrace) -> Recovery {
        let elapsed = now.timeIntervalSince(start)
        if elapsed < max(0, planned) + max(0, grace) {
            return .resume
        }
        return .close(actualSeconds: creditedSeconds(start: start, planned: planned, now: now))
    }

    /// Undo of a tick that ended a running session: whether that session may
    /// run again. Not when it is gone (deleted), still open (nothing ended
    /// it), or another session runs now (never two at once).
    static func canResumeAfterUndo(sessionGone: Bool, sessionOpen: Bool, otherRunning: Bool) -> Bool {
        !sessionGone && !sessionOpen && !otherRunning
    }
}
