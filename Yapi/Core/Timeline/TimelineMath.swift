import Foundation

/// Pure rules for the day timeline: where a block stands against now (for the
/// draining bar) and where the free stretches are (gaps as breathing room).
/// No SwiftUI, no SwiftData, so it is checked on Linux in LogicChecks.
enum TimelineMath {
    enum Phase: Equatable {
        case upcoming
        case current
        case past
    }

    /// Where one block stands at `now`.
    struct Progress: Equatable {
        let phase: Phase
        /// 0 before the block starts, 1 once it has ended.
        let fractionElapsed: Double
        /// 1 before the block starts, 0 once it has ended.
        let fractionLeft: Double
        /// Whole minutes still to go, rounded up. The full length while
        /// upcoming, 0 once past.
        let minutesLeft: Int
    }

    /// A timed stretch: a block, or a free gap between blocks.
    struct Span: Equatable {
        let start: Date
        let end: Date

        init(start: Date, end: Date) {
            self.start = start
            self.end = max(end, start)
        }

        var duration: TimeInterval { end.timeIntervalSince(start) }
        /// Whole minutes, rounded down.
        var minutes: Int { Int(duration / 60) }
    }

    /// Phase and fractions for a block that starts at `start` and lasts
    /// `duration` seconds. A block is current from its start up to (not
    /// including) its end. A zero-length block is never current: it is
    /// upcoming before its start and past from then on.
    static func progress(start: Date, duration: TimeInterval, now: Date) -> Progress {
        let length = max(0, duration)
        let end = start.addingTimeInterval(length)

        let phase: Phase
        if now < start {
            phase = .upcoming
        } else if now < end {
            phase = .current
        } else {
            phase = .past
        }

        let elapsed: Double
        switch phase {
        case .upcoming:
            elapsed = 0
        case .past:
            elapsed = 1
        case .current:
            elapsed = length > 0 ? clamp01(now.timeIntervalSince(start) / length) : 1
        }

        let secondsLeft = max(0, end.timeIntervalSince(max(now, start)))
        let minutesLeft = phase == .past ? 0 : Int((secondsLeft / 60).rounded(.up))

        return Progress(phase: phase,
                        fractionElapsed: elapsed,
                        fractionLeft: clamp01(1 - elapsed),
                        minutesLeft: minutesLeft)
    }

    /// Free stretches between timed blocks, from `now` (or `dayStart`, if that
    /// is later) until `dayEnd`. Overlapping or touching blocks are merged
    /// first. Gaps shorter than `minMinutes` are left out. Sorted by start.
    static func freeGaps(blocks: [Span], dayStart: Date, dayEnd: Date, now: Date, minMinutes: Int = 15) -> [Span] {
        let lower = max(dayStart, now)
        let upper = dayEnd
        guard lower < upper else { return [] }

        // Clip every block to the window, drop the ones with no time inside it.
        let clipped: [Span] = blocks.compactMap { (block: Span) -> Span? in
            let s = max(block.start, lower)
            let e = min(block.end, upper)
            return e > s ? Span(start: s, end: e) : nil
        }
        .sorted { $0.start < $1.start }

        // Merge overlapping or touching blocks.
        var merged: [Span] = []
        for block in clipped {
            if let last = merged.last, block.start <= last.end {
                merged[merged.count - 1] = Span(start: last.start, end: max(last.end, block.end))
            } else {
                merged.append(block)
            }
        }

        let minimum = TimeInterval(max(0, minMinutes) * 60)
        var gaps: [Span] = []
        var cursor = lower
        for block in merged {
            if block.start > cursor, block.start.timeIntervalSince(cursor) >= minimum {
                gaps.append(Span(start: cursor, end: block.start))
            }
            cursor = max(cursor, block.end)
        }
        if upper > cursor, upper.timeIntervalSince(cursor) >= minimum {
            gaps.append(Span(start: cursor, end: upper))
        }
        return gaps
    }

    private static func clamp01(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
