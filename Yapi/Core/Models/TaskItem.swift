import Foundation
import SwiftData

/// A captured task.
///
/// Named `TaskItem` (not `Task`) on purpose: a SwiftData model called `Task`
/// shadows Swift Concurrency's `Task`, which breaks every `Task { ... }` in the app.
@Model
final class TaskItem {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    /// Exactly what the user typed or said. Never shown as a correction, only kept.
    var rawInput: String = ""
    var createdAt: Date = Date()

    /// The day this belongs to (start of day) when only a day is known.
    var scheduledDate: Date?
    /// The exact start time, when a time was said or picked.
    var scheduledTime: Date?
    /// Expected length in seconds, buffer included. When nobody said a length
    /// this is a quiet default used only for layout and "now" detection.
    var duration: TimeInterval = 1800
    /// True only when the user actually said a length ("for 20 min"). The UI
    /// shows the duration only then, so a default is never presented as a fact.
    var durationWasStated: Bool = false

    var completed: Bool = false
    /// A quiet local reminder, only when he said a clock time, asked to be
    /// reminded, or picked a time himself. Never for a guessed time.
    var remindMe: Bool = false
    var completedAt: Date?

    // Pet reactions + positive "you came back" framing
    var markedAsHard: Bool = false
    var returnCount: Int = 0
    /// Set the first time this task is finished, so the cumulative "things
    /// done" tally counts it once even if it is reopened and finished again.
    var countedInDoneTally: Bool = false

    // Parsed metadata
    var inferredFolder: String?
    @Relationship(deleteRule: .nullify, inverse: \Person.tasks) var people: [Person] = []
    /// Inverse of FocusSession.task, so deleting a task cleanly detaches its sessions.
    @Relationship(deleteRule: .nullify, inverse: \FocusSession.task) var focusSessions: [FocusSession] = []
    /// Which parser produced the current fields: "on-device", "rules" or "you".
    var parsedBy: String = "rules"
    /// Set when the user edited the chips in the capture panel, so a later
    /// background refinement never overwrites their choice.
    var userEditedFields: Bool = false

    // Return-after-absence ranking
    var lastTouchedAt: Date = Date()

    /// Old undated tasks quietly rest instead of piling up as "overdue".
    var isResting: Bool = false

    // MARK: - Evidence-informed methods (helpful habits, not medical treatment)
    
    /// Implementation intention (Gollwitzer): "When ___, I'll ___"
    var implementationIntention: String = ""
    
    /// Time estimation practice: estimated minutes when starting
    var estimatedMinutes: Int = 0
    var actualMinutes: Int = 0
    var estimateRecordedAt: Date?
    
    /// Behavioral activation: tiny next step under 2 minutes
    var tinyNextStep: String = ""
    var tinyStepMoodBefore: Int = 0  // 1-5, 0 means not set
    var tinyStepMoodAfter: Int = 0
    var tinyStepCompletedAt: Date?
    var stuckMarkedAt: Date?  // When user tapped "I'm stuck"

    init(
        title: String,
        notes: String = "",
        rawInput: String = "",
        scheduledDate: Date? = nil,
        scheduledTime: Date? = nil,
        duration: TimeInterval = 1800,
        inferredFolder: String? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.notes = notes
        self.rawInput = rawInput.isEmpty ? title : rawInput
        self.createdAt = Date()
        self.scheduledDate = scheduledDate
        self.scheduledTime = scheduledTime
        self.duration = duration
        self.completed = false
        self.markedAsHard = false
        self.returnCount = 0
        self.inferredFolder = inferredFolder
        self.people = []
        self.lastTouchedAt = Date()
        self.isResting = false
    }

    var hasDeadline: Bool { scheduledDate != nil || scheduledTime != nil }

    /// The day this task lives on, if any.
    var day: Date? {
        if let scheduledTime { return Calendar.current.startOfDay(for: scheduledTime) }
        if let scheduledDate { return Calendar.current.startOfDay(for: scheduledDate) }
        return nil
    }

    var endTime: Date? { scheduledTime?.addingTimeInterval(duration) }

    func isOn(day: Date) -> Bool {
        guard let mine = self.day else { return false }
        return Calendar.current.isDate(mine, inSameDayAs: day)
    }

    func touch() { lastTouchedAt = Date() }

    /// One quiet line for rows: his When / I'll plan, else the tiny next step,
    /// plus a pending time guess. Nil when none of these are set.
    var methodsCaption: String? { captionLine(showingGuess: true) }

    /// The same line; `showingGuess` false leaves out the pending time guess
    /// (Today's river, where a stated length already shows beside the time).
    func captionLine(showingGuess: Bool) -> String? {
        var parts: [String] = []
        if !implementationIntention.isEmpty {
            parts.append(implementationIntention)
        } else if !tinyNextStep.isEmpty && tinyStepCompletedAt == nil {
            parts.append(Copy.taskTinyStep + ": " + tinyNextStep)
        }
        if showingGuess && !completed && estimatedMinutes > 0 && actualMinutes == 0 {
            parts.append(String(format: Copy.estimateGuessed, estimatedMinutes))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func incrementReturn() {
        returnCount += 1
        CompanionStore.recordCameBack()
        touch()
    }

    func complete() {
        if !countedInDoneTally {
            countedInDoneTally = true
            CompanionStore.recordDone()
        }
        let now = Date()
        completed = true
        completedAt = now
        // How long it really took: focus time on this task first, else the
        // time since his guess when that is short and on the same day. Left at
        // 0 when Yapi can't tell, so a Monday guess ticked on Wednesday never
        // counts as two days of work. Only `actualMinutes` is written here;
        // `duration` and `durationWasStated` are never touched.
        if actualMinutes == 0 {
            let guessedAt: Date? = estimatedMinutes > 0 ? estimateRecordedAt : nil
            let spans: [DurationLearning.FocusSpan] = focusSessions.map { session in
                DurationLearning.FocusSpan(start: session.startTime, end: session.endTime,
                                           seconds: session.actualDuration, planned: session.plannedDuration)
            }
            let focus = DurationLearning.focusSeconds(spans, since: guessedAt, now: now)
            actualMinutes = DurationLearning.actualMinutes(guessedAt: guessedAt, completedAt: now, focusSeconds: focus) ?? 0
        }
        // A focus session still running on this task ends with it (time
        // capped at its plan), so the menu bar stops showing it.
        FocusSessions.endIfFocusing(on: self, now: now)
        touch()
    }

    /// "Similar tasks took about N min", from his own finished tasks. Only a
    /// suggestion to tap; never applied to a task by itself.
    static func suggestedMinutes(for title: String, folder: String?, among tasks: [TaskItem]) -> Int? {
        guard let key = DurationLearning.kindKey(title: title, folder: folder) else { return nil }
        let history: [DurationLearning.Sample] = tasks.compactMap { (t: TaskItem) -> DurationLearning.Sample? in
            guard t.completed, t.actualMinutes > 0,
                  let k = DurationLearning.kindKey(title: t.title, folder: t.inferredFolder) else { return nil }
            // 4 hours or more with no focus session can only be an old
            // guess-to-tick wall clock from before this rule; skip it.
            if t.focusSessions.isEmpty && TimeInterval(t.actualMinutes * 60) >= DurationLearning.maxWallClockSeconds { return nil }
            return DurationLearning.Sample(key: k, minutes: t.actualMinutes)
        }
        return DurationLearning.suggestedMinutes(key: key, history: history)
    }

    func reopen() {
        completed = false
        completedAt = nil
        // Cleared so the next tick measures again (complete() only fills it when 0).
        actualMinutes = 0
        touch()
    }

    /// Moves the task to tomorrow, keeping the same clock time if it had one.
    func moveToTomorrow() {
        let cal = Calendar.current
        if let time = scheduledTime {
            let base = max(time, Date())
            var comps = cal.dateComponents([.hour, .minute], from: time)
            let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: base)) ?? base
            comps.year = cal.component(.year, from: tomorrow)
            comps.month = cal.component(.month, from: tomorrow)
            comps.day = cal.component(.day, from: tomorrow)
            scheduledTime = cal.date(from: comps)
            scheduledDate = scheduledTime.map { cal.startOfDay(for: $0) }
        } else {
            scheduledDate = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
        }
        isResting = false
        touch()
    }

    /// Gentle snooze from the menu bar: pushes the start later, never guilt.
    func snooze(minutes: Int, now: Date = Date()) {
        let base = max(scheduledTime ?? now, now)
        let next = base.addingTimeInterval(TimeInterval(minutes * 60))
        scheduledTime = next
        scheduledDate = Calendar.current.startOfDay(for: next)
        isResting = false
        touch()
    }

    /// "This evening": today at 6 PM, or in an hour if it is already evening.
    func moveToThisEvening(now: Date = Date()) {
        let cal = Calendar.current
        var target = cal.date(bySettingHour: 18, minute: 0, second: 0, of: now) ?? now
        if target <= now { target = now.addingTimeInterval(3600) }
        scheduledTime = target
        scheduledDate = cal.startOfDay(for: target)
        isResting = false
        touch()
    }
}
