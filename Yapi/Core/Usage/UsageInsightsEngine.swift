import Foundation

/// Pure, framework-free analysis of local usage. Turns raw app stretches into a
/// handful of calm, useful observations. No scores, no "wasted", no ranking of
/// good vs bad apps: the person decides what any of it means.
struct UsageSegment: Equatable {
    var start: Date
    var duration: TimeInterval
    var appName: String
    var bundleID: String
    var end: Date { start.addingTimeInterval(duration) }
}

struct FocusSegment: Equatable {
    var start: Date
    var duration: TimeInterval
}

struct AppShare: Identifiable, Equatable {
    var id: String { bundleID }
    var appName: String
    var bundleID: String
    var duration: TimeInterval
    var share: Double // 0...1 of tracked time
}

struct HourBucket: Identifiable, Equatable {
    var id: Int { hour }
    var hour: Int // 0...23
    var duration: TimeInterval
    var switches: Int
}

struct UsageObservation: Identifiable, Equatable {
    enum Kind: String { case rhythm, stretch, switching, focus, comeback, apps }
    var id: String { kind.rawValue + text }
    var kind: Kind
    var text: String
}

struct UsageReport: Equatable {
    var rangeDays: Int
    var totalTracked: TimeInterval
    var activeDays: Int
    var hourly: [HourBucket] // always 24 entries
    var topApps: [AppShare]
    var longestStretch: UsageSegment?
    var totalSwitches: Int
    var focusTotal: TimeInterval
    var focusSessions: Int
    var observations: [UsageObservation]

    var isEmpty: Bool { totalTracked < 60 }
}

enum UsageInsightsEngine {
    /// Two stretches in the same app separated by less than this count as one.
    static let mergeGap: TimeInterval = 90

    static func report(
        samples: [UsageSegment],
        focus: [FocusSegment] = [],
        comebackTasks: Int = 0,
        days: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> UsageReport {
        let startOfToday = calendar.startOfDay(for: now)
        let rangeStart = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: startOfToday) ?? startOfToday
        let inRange = samples
            .filter { $0.end > rangeStart && $0.start <= now && $0.duration > 0 }
            .sorted { $0.start < $1.start }

        let merged = mergeAdjacent(inRange)
        let total = inRange.reduce(0) { $0 + $1.duration }

        // Hour-of-day buckets (time split across hour boundaries)
        var hourTime = Array(repeating: 0.0, count: 24)
        var hourSwitches = Array(repeating: 0, count: 24)
        for seg in inRange {
            var cursor = max(seg.start, rangeStart)
            let end = seg.end
            while cursor < end {
                let hour = calendar.component(.hour, from: cursor)
                let nextHour = calendar.dateInterval(of: .hour, for: cursor)?.end ?? end
                let slice = min(end, nextHour).timeIntervalSince(cursor)
                hourTime[hour] += slice
                cursor = min(end, nextHour)
            }
        }
        var switches = 0
        for (prev, next) in zip(merged, merged.dropFirst()) where prev.bundleID != next.bundleID {
            if next.start.timeIntervalSince(prev.end) < 10 * 60 { // only count real hand-offs, not overnight gaps
                switches += 1
                hourSwitches[calendar.component(.hour, from: next.start)] += 1
            }
        }
        let hourly = (0..<24).map { HourBucket(hour: $0, duration: hourTime[$0], switches: hourSwitches[$0]) }

        // Top apps
        var perApp: [String: (name: String, time: TimeInterval)] = [:]
        for seg in inRange {
            let current = perApp[seg.bundleID]
            perApp[seg.bundleID] = (current?.name ?? seg.appName, (current?.time ?? 0) + seg.duration)
        }
        let topApps = perApp
            .map { AppShare(appName: $0.value.name, bundleID: $0.key, duration: $0.value.time, share: total > 0 ? $0.value.time / total : 0) }
            .sorted { $0.duration != $1.duration ? $0.duration > $1.duration : $0.appName < $1.appName }
            .prefix(5)

        let longest = merged.max { $0.duration < $1.duration }
        let activeDays = Set(inRange.map { calendar.startOfDay(for: $0.start) }).count

        let focusInRange = focus.filter { $0.start >= rangeStart && $0.start <= now }
        let focusTotal = focusInRange.reduce(0) { $0 + $1.duration }

        var report = UsageReport(
            rangeDays: days,
            totalTracked: total,
            activeDays: activeDays,
            hourly: hourly,
            topApps: Array(topApps),
            longestStretch: longest,
            totalSwitches: switches,
            focusTotal: focusTotal,
            focusSessions: focusInRange.count,
            observations: []
        )
        report.observations = observations(for: report, comebackTasks: comebackTasks, calendar: calendar, now: now)
        return report
    }

    /// Joins back-to-back stretches of the same app (the tracker splits long
    /// stretches every few minutes so hourly buckets stay accurate).
    static func mergeAdjacent(_ segments: [UsageSegment]) -> [UsageSegment] {
        var out: [UsageSegment] = []
        for seg in segments.sorted(by: { $0.start < $1.start }) {
            if var last = out.last, last.bundleID == seg.bundleID, seg.start.timeIntervalSince(last.end) <= mergeGap {
                last.duration = max(last.end, seg.end).timeIntervalSince(last.start)
                out[out.count - 1] = last
            } else {
                out.append(seg)
            }
        }
        return out
    }

    static func partOfDay(_ hour: Int) -> String {
        switch hour {
        case 5..<12: return Copy.partMorning
        case 12..<17: return Copy.partAfternoon
        case 17..<21: return Copy.partEvening
        default: return Copy.partNight
        }
    }

    static func hourLabel(_ hour: Int) -> String {
        var comps = DateComponents()
        comps.hour = hour
        let date = Calendar.current.date(from: comps) ?? Date()
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("j")
        return f.string(from: date)
    }

    static func observations(for r: UsageReport, comebackTasks: Int, calendar: Calendar, now: Date) -> [UsageObservation] {
        guard !r.isEmpty else { return [] }
        var out: [UsageObservation] = []

        // 1. Rhythm: the part of day with the most tracked time.
        var parts: [String: TimeInterval] = [:]
        for b in r.hourly { parts[partOfDay(b.hour), default: 0] += b.duration }
        if let busiest = parts.max(by: { $0.value < $1.value }), busiest.value >= 30 * 60 {
            out.append(.init(kind: .rhythm, text: String(format: Copy.obsRhythm, busiest.key.lowercased())))
        }

        // 2. Longest unbroken stretch, a quiet win.
        if let s = r.longestStretch, s.duration >= 20 * 60 {
            let when = calendar.isDate(s.start, inSameDayAs: now)
                ? Copy.whenToday.lowercased()
                : Format.day(s.start)
            out.append(.init(kind: .stretch, text: String(format: Copy.obsStretch, Format.minutes(s.duration), s.appName, when)))
        }

        // 3. Steadiest vs busiest-switching hours (only hours with enough data).
        let meaningful = r.hourly.filter { $0.duration >= 20 * 60 }
        if meaningful.count >= 3 {
            let rate: (HourBucket) -> Double = { Double($0.switches) / max($0.duration / 3600, 0.25) }
            if let calm = meaningful.min(by: { rate($0) < rate($1) }),
               let busy = meaningful.max(by: { rate($0) < rate($1) }),
               calm.hour != busy.hour, rate(busy) >= 2 * max(rate(calm), 1) {
                out.append(.init(kind: .switching, text: String(format: Copy.obsSteadyHour, hourLabel(calm.hour))))
                out.append(.init(kind: .switching, text: String(format: Copy.obsBusyHour, hourLabel(busy.hour))))
            }
        }

        // 4. Focus sessions, counted as time given, never as a goal missed.
        if r.focusSessions > 0 {
            out.append(.init(kind: .focus, text: String(format: Copy.obsFocus, Format.minutes(r.focusTotal), r.focusSessions)))
        }

        // 5. Coming back is progress.
        if comebackTasks > 0 {
            out.append(.init(kind: .comeback, text: String(format: Copy.obsComeback, comebackTasks)))
        }

        // 6. Where the time went, neutrally.
        if let top = r.topApps.first, top.share >= 0.25 {
            out.append(.init(kind: .apps, text: String(format: Copy.obsTopApp, top.appName, Int((top.share * 100).rounded()))))
        }
        return out
    }
}
