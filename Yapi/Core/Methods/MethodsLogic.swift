import Foundation

/// Pure Foundation logic behind the methods features, so LogicChecks can run
/// it without SwiftData or notifications.
enum MethodsLogic {

    // MARK: - Time estimation

    struct EstimateRecord {
        let estimated: Int  // minutes
        let actual: Int     // minutes
        let date: Date

        var ratio: Double {
            guard estimated > 0 else { return 1.0 }
            return Double(actual) / Double(estimated)
        }
    }

    struct EstimateInsight {
        /// Median of actual / guess, so one odd task can't flip the result.
        let typicalRatio: Double
        let totalEstimates: Int
        let encouragement: String

        var ratioText: String {
            if typicalRatio < 0.7 { return Copy.estimateRatioLess }
            if typicalRatio < 1.3 { return Copy.estimateRatioAbout }
            return Copy.estimateRatioMore
        }
    }

    static var encouragements: [String] { Copy.estimateEncouragements }

    /// Uses the median ratio. Records without a real actual time (0 minutes)
    /// are left out.
    static func estimateInsight(from records: [EstimateRecord]) -> EstimateInsight? {
        let usable = records.filter { $0.estimated > 0 && $0.actual > 0 }
        guard let typical = DurationLearning.medianRatio(usable.map(\.ratio)) else { return nil }
        let pool = encouragements
        // Stable per count (no random text jumping around on every redraw).
        let text = pool.isEmpty ? "" : pool[usable.count % pool.count]
        return EstimateInsight(typicalRatio: typical, totalEstimates: usable.count, encouragement: text)
    }

    /// Minutes from when he guessed to when he finished, at least 1. Kept for
    /// reference; completing a task now uses `DurationLearning.actualMinutes`,
    /// which prefers focus time and ignores multi-day gaps.
    static func actualMinutes(from start: Date, to end: Date) -> Int {
        max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
    }

    // MARK: - Reminder limits

    /// Optional limits on reminders: a daily cap and quiet hours.
    struct ReminderLimits: Equatable {
        var maxPerDay = 3
        var quietStartHour = 22
        var quietEndHour = 8

        /// Quiet hours can wrap midnight (22 to 8) or not (13 to 15).
        func isQuiet(hour: Int) -> Bool {
            if quietStartHour == quietEndHour { return false }
            if quietStartHour < quietEndHour { return hour >= quietStartHour && hour < quietEndHour }
            return hour >= quietStartHour || hour < quietEndHour
        }

        func allows(at date: Date, alreadyThatDay: Int, calendar: Calendar = .current) -> Bool {
            alreadyThatDay < maxPerDay && !isQuiet(hour: calendar.component(.hour, from: date))
        }
    }

    // MARK: - Week

    /// Monday of the week containing `date`.
    static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        let weekday = calendar.component(.weekday, from: date)
        let daysToMonday = (weekday == 1) ? -6 : (2 - weekday)
        return calendar.date(byAdding: .day, value: daysToMonday, to: calendar.startOfDay(for: date)) ?? date
    }

    // MARK: - Implementation intention

    /// "When I open my laptop, I'll write one line" from its two halves.
    static func intentionText(when cue: String, then action: String) -> String {
        let c = cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = action.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty || !a.isEmpty else { return "" }
        let cuePart = c.lowercased().hasPrefix("when ") ? c : "When " + c
        let actPart = a.lowercased().hasPrefix("i'll ") || a.lowercased().hasPrefix("i will ") ? a : "I'll " + a
        if c.isEmpty { return actPart }
        if a.isEmpty { return cuePart }
        return cuePart + ", " + actPart
    }

    /// Splits a saved intention back into its two halves for editing.
    static func intentionParts(_ text: String) -> (cue: String, action: String) {
        var cue = ""
        var action = text
        if let r = text.range(of: ", I'll ") ?? text.range(of: ", i'll ") {
            cue = String(text[..<r.lowerBound])
            action = String(text[r.upperBound...])
        } else if text.hasPrefix("I'll ") {
            action = String(text.dropFirst(5))
        } else if text.lowercased().hasPrefix("when ") {
            cue = text
            action = ""
        }
        if cue.lowercased().hasPrefix("when ") { cue = String(cue.dropFirst(5)) }
        return (cue, action)
    }

    // MARK: - Habit anchor

    /// "Every morning, after I make coffee"
    static func scheduleLine(schedule: String, anchor: String) -> String {
        let a = anchor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty else { return schedule }
        // Keep "I" capitalised: only the word "After" itself is lowered.
        let phrase = a.lowercased().hasPrefix("after ") ? "after " + a.dropFirst(6) : "after " + a
        return schedule + ", " + phrase
    }
}
