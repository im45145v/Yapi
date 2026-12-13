import Foundation

/// Framework-free rules for coming back after a gap: when the "Welcome back"
/// card shows, which (at most three) tasks it offers, and when an undated task
/// quietly rests. Plain Foundation so LogicChecks can run it on any machine.
/// Never counts what was missed, never labels anything overdue.
enum ReturnLogic {
    /// Calendar days without using Yapi before the card shows (research brief §1.5).
    static let minimumGapDays = 2
    /// The card never offers more than this.
    static let maxReturnTasks = 3
    /// Undated tasks untouched for longer than this rest (nothing is deleted).
    static let staleThreshold: TimeInterval = 14 * 24 * 60 * 60

    /// Whole calendar days between two moments (start of day to start of day),
    /// so Mon 23:00 to Wed 01:00 is 2, and Mon 09:00 to Tue 20:00 is 1.
    static func calendarDays(from start: Date, to end: Date, calendar: Calendar) -> Int {
        let a = calendar.startOfDay(for: start)
        let b = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// True when this visit comes after a gap of at least `minDays` calendar
    /// days. No record of a visit (first run) is never a return.
    static func isReturn(lastEngaged: Date?, now: Date, calendar: Calendar, minDays: Int = ReturnLogic.minimumGapDays) -> Bool {
        guard let lastEngaged else { return false }
        return calendarDays(from: lastEngaged, to: now, calendar: calendar) >= minDays
    }

    /// True for the first visit on a calendar day (or the first visit ever).
    static func isFirstEngagementOfDay(lastEngaged: Date?, now: Date, calendar: Calendar) -> Bool {
        guard let lastEngaged else { return true }
        return !calendar.isDate(lastEngaged, inSameDayAs: now)
    }

    /// Undated tasks untouched for longer than `threshold` rest. A task with a
    /// date or time never rests on its own.
    static func shouldRest(lastTouched: Date, isDated: Bool, now: Date, threshold: TimeInterval = ReturnLogic.staleThreshold) -> Bool {
        guard !isDated else { return false }
        return now.timeIntervalSince(lastTouched) > threshold
    }

    /// The best `max` candidates, best first. Ties go to the newer task, then
    /// by id, so the order never shuffles between opens.
    static func top(_ candidates: [ReturnCandidate], max limit: Int = ReturnLogic.maxReturnTasks) -> [ReturnCandidate] {
        guard limit > 0 else { return [] }
        let sorted = candidates.sorted { a, b in
            let sa = a.score
            let sb = b.score
            if sa != sb { return sa > sb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.id.uuidString < b.id.uuidString
        }
        return Array(sorted.prefix(limit))
    }
}

/// What the return ranking needs to know about one open task.
/// Order of care: real deadlines, then people waiting, then recently touched.
struct ReturnCandidate: Equatable {
    var id: UUID
    /// Calendar days from today to the task's day (0 is today, negative is a
    /// day that slipped by). nil for an undated task.
    var dayOffset: Int?
    var hasPeople: Bool
    var daysSinceTouched: Int
    var returnCount: Int
    var createdAt: Date

    var score: Double {
        var score = 0.0
        if let dayOffset {
            switch dayOffset {
            case ...0: score += 100 // today, or a day that slipped by (never labelled "overdue")
            case 1: score += 80
            case 2...3: score += 60
            case 4...7: score += 40
            default: score += 10
            }
        }
        if hasPeople { score += 50 } // someone is waiting
        score += Swift.max(0, 30 - Double(Swift.max(0, daysSinceTouched)))
        score += Swift.min(Double(returnCount) * 5, 20) // coming back counts
        return score
    }
}

extension ReturnCandidate {
    /// Builds a candidate from dates. `day` is the task's day (any time on it).
    init(id: UUID, day: Date?, hasPeople: Bool, lastTouchedAt: Date, returnCount: Int, createdAt: Date, now: Date, calendar: Calendar) {
        self.init(
            id: id,
            dayOffset: day.map { ReturnLogic.calendarDays(from: now, to: $0, calendar: calendar) },
            hasPeople: hasPeople,
            daysSinceTouched: calendar.dateComponents([.day], from: lastTouchedAt, to: now).day ?? 0,
            returnCount: returnCount,
            createdAt: createdAt
        )
    }
}
