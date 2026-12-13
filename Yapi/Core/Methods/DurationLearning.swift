import Foundation

/// Quietly learns how long kinds of tasks really take, from his own finished
/// tasks on this Mac. Pure Foundation so LogicChecks can run it.
///
/// It only ever suggests a number for him to tap. It never sets a task's
/// duration by itself (Yapi does not invent durations).
enum DurationLearning {

    /// Wall-clock time from the guess to the tick only counts when it is
    /// shorter than this and on the same day; longer means he did other things.
    static let maxWallClockSeconds: TimeInterval = 4 * 3600

    /// Fewest finished tasks of one kind before Yapi suggests anything.
    static let minimumSamples = 3

    /// Focus time under a minute (a session started and stopped by mistake)
    /// says nothing about the task, so the guess-to-tick rule decides instead.
    static let minFocusSeconds: TimeInterval = 60

    static let suggestionRange = 5...180

    // MARK: - Actual time

    /// How long a task really took, in minutes, or nil when Yapi can't tell.
    ///
    /// Summed focus time wins when there is at least a minute of it. Otherwise the time from the
    /// guess to the tick is used, but only when it is under 4 hours and on the
    /// same calendar day: a guess on Monday ticked on Wednesday says nothing
    /// about how long the work took.
    static func actualMinutes(
        guessedAt: Date?,
        completedAt: Date,
        focusSeconds: TimeInterval,
        calendar: Calendar = .current
    ) -> Int? {
        if focusSeconds >= minFocusSeconds {
            return max(1, Int((focusSeconds / 60).rounded()))
        }
        guard let guessedAt else { return nil }
        let elapsed = completedAt.timeIntervalSince(guessedAt)
        guard elapsed >= 0, elapsed < maxWallClockSeconds,
              calendar.isDate(guessedAt, inSameDayAs: completedAt) else { return nil }
        return max(1, Int((elapsed / 60).rounded()))
    }

    /// One focus session, reduced to what the sum needs.
    struct FocusSpan {
        let start: Date
        let end: Date?
        let seconds: TimeInterval
        /// The session's planned length. A session still open is never
        /// counted past it; 0 means unknown (no cap).
        var planned: TimeInterval = 0
    }

    /// Focus time spent on a task, in seconds. With a guess time, only
    /// sessions that ended after the guess count. A session still running is
    /// counted up to now, but never past its planned length (a forgotten
    /// "10 min on this" ticked two hours later counts as 10 minutes). With no
    /// known plan it counts only when it began under 4 hours ago (most likely
    /// one that was never ended otherwise).
    static func focusSeconds(_ spans: [FocusSpan], since: Date?, now: Date) -> TimeInterval {
        var total: TimeInterval = 0
        for span in spans {
            let end = span.end ?? now
            if let since, end < since { continue }
            if span.end != nil {
                total += max(0, span.seconds)
            } else {
                let running = now.timeIntervalSince(span.start)
                guard running > 0 else { continue }
                if span.planned > 0 {
                    total += min(running, span.planned)
                } else if running < maxWallClockSeconds {
                    total += running
                }
            }
        }
        return total
    }

    // MARK: - Median

    /// Median of guess-to-actual ratios, so one odd task can't flip the result.
    static func medianRatio(_ ratios: [Double]) -> Double? {
        median(ratios.filter { $0.isFinite && $0 > 0 })
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    // MARK: - Kind of task

    /// Words skipped when looking for the first verb-ish word.
    static let fillerWords: Set<String> = [
        "i", "ll", "im", "to", "a", "an", "the", "need", "needs", "must",
        "should", "have", "has", "gotta", "please", "maybe", "try", "just",
        "will", "lets", "let", "quickly", "remember", "remind", "me", "finally"
    ]

    /// A rough kind for a task: its first verb-ish word plus its folder, like
    /// "call|relationships". Latin letters only (a to z); titles in other
    /// scripts give nil rather than a wrong guess.
    static func kindKey(title: String, folder: String?) -> String? {
        let words = title.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
        guard let word = words.first(where: { !fillerWords.contains($0) }) else { return nil }
        let isLatin = word.unicodeScalars.allSatisfy { $0.value >= 97 && $0.value <= 122 }
        guard isLatin, word.count >= 2 else { return nil }
        let folderPart = (folder ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return word + "|" + folderPart
    }

    // MARK: - Suggestion

    struct Sample {
        let key: String
        let minutes: Int
    }

    /// "Similar tasks took about N min": the median of at least 3 finished
    /// tasks of the same kind, rounded to the nearest 5 and kept to 5...180.
    static func suggestedMinutes(key: String?, history: [Sample]) -> Int? {
        guard let key else { return nil }
        let minutes = history.filter { $0.key == key && $0.minutes > 0 }.map { Double($0.minutes) }
        guard minutes.count >= minimumSamples, let mid = median(minutes) else { return nil }
        let rounded = Int((mid / 5).rounded()) * 5
        return min(suggestionRange.upperBound, max(suggestionRange.lowerBound, rounded))
    }
}
