import Foundation

/// One capture, as plain values (from CaptureRecord), so the math is testable.
struct CaptureEvent: Equatable {
    let date: Date
    let spoken: Bool
    let taskCount: Int
}

/// Calm counts of how Ashish captures. Only real records; nothing estimated.
/// No streaks, no goals, no "missed days".
struct CaptureStats: Equatable {
    var captures = 0
    var tasks = 0
    var spoken = 0
    var typed = 0
    var daysWithCaptures = 0
    var firstCapture: Date?
    /// Captures per day for the grid, oldest first, `gridDays` long, ending today.
    var daily: [Int] = []

    static let gridDays = 84 // 12 weeks

    static func make(_ events: [CaptureEvent], rangeDays: Int, now: Date = Date(), calendar: Calendar = .current) -> CaptureStats {
        var stats = CaptureStats()
        let today = calendar.startOfDay(for: now)
        guard let rangeStart = calendar.date(byAdding: .day, value: -(max(1, rangeDays) - 1), to: today) else { return stats }
        var days = Set<Date>()
        for e in events where e.date >= rangeStart && e.date <= now {
            stats.captures += 1
            stats.tasks += e.taskCount
            if e.spoken { stats.spoken += 1 } else { stats.typed += 1 }
            days.insert(calendar.startOfDay(for: e.date))
        }
        stats.daysWithCaptures = days.count
        stats.firstCapture = events.map(\.date).min()

        var perDay: [Date: Int] = [:]
        for e in events { perDay[calendar.startOfDay(for: e.date), default: 0] += 1 }
        stats.daily = (0..<gridDays).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            return perDay[day] ?? 0
        }
        return stats
    }
}
