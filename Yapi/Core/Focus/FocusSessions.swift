import Foundation
import SwiftData
import Combine

/// The one place a focus session starts, gets more time and ends, so the
/// menu bar and the Focus screen do exactly the same thing. Also tidies up
/// at launch: a session left open by a quit or a crash is picked back up if
/// it could still be running, otherwise closed with the time it is credited.
/// Sessions are never deleted.
enum FocusSessions {
    /// The menu bar's one-click start.
    static let quickMinutes = 10

    /// When Yapi last quit normally (written in applicationWillTerminate,
    /// cleared after launch recovery). A session left open by a normal quit is
    /// credited up to the quit, not up to the relaunch.
    static let quitAtKey = "yapi.focus.quitAt"

    /// Sessions Undo let run on (resumeAfterUndo), whose return was already
    /// counted when the tick ended them. In memory only.
    static var returnCredit = ReturnCredit()

    /// What a one-click start says he is doing: the tiny next step if one is
    /// set and not done yet, else the task's title.
    static func quickIntent(for task: TaskItem) -> String {
        let step = task.tinyNextStep.trimmingCharacters(in: .whitespacesAndNewlines)
        if !step.isEmpty && task.tinyStepCompletedAt == nil { return step }
        return task.title
    }

    @discardableResult
    static func start(task: TaskItem?, intent: String, planned: TimeInterval,
                      context: ModelContext, appState: AppState, companion: CompanionService) -> FocusSession {
        let trimmed = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = FocusSession(task: task, intent: trimmed.isEmpty ? (task?.title ?? "") : trimmed, plannedDuration: planned)
        context.insert(session)
        task?.touch()
        try? context.save()
        appState.activeFocusSession = session
        appState.focusTaskID = nil
        companion.reactToFocusStart()
        return session
    }

    /// "+5 min". Counts from now once the planned time is used up.
    static func addTime(_ seconds: TimeInterval = 5 * 60, context: ModelContext, appState: AppState, now: Date = Date()) {
        guard let session = appState.activeFocusSession else { return }
        session.plannedDuration = FocusClock.extended(start: session.startTime, planned: session.plannedDuration, now: now, by: seconds)
        try? context.save()
        appState.objectWillChange.send()
    }

    /// Ends the running session. Ending early is fine; the caller shows
    /// "You worked ..." with the returned session.
    @discardableResult
    static func end(context: ModelContext, appState: AppState, companion: CompanionService, now: Date = Date()) -> FocusSession? {
        guard let session = appState.activeFocusSession else { return nil }
        session.end(early: now.timeIntervalSince(session.startTime) < session.plannedDuration - 60)
        // Working on it again = coming back, which counts. Once per session:
        // not again for one an Undo let run on after a tick counted it.
        if returnCredit.countsReturn(endingSession: session.id) {
            session.task?.incrementReturn()
        }
        try? context.save()
        appState.activeFocusSession = nil
        companion.reactToFocusEnd()
        return session
    }

    /// Ticking a task that the running session is on ends that session, so
    /// the menu bar stops showing it. Its time is capped at the plan, like a
    /// session closed at launch: a forgotten "10 min on this" ticked two hours
    /// later records 10 minutes, not 120. Matches by id, since the task may
    /// come from another context (the capture panel).
    @discardableResult
    static func endIfFocusing(on task: TaskItem, appState: AppState = .shared,
                              companion: CompanionService = .shared, now: Date = Date()) -> FocusSession? {
        guard let session = appState.activeFocusSession,
              let focusTask = session.task, focusTask.id == task.id else { return nil }
        let credited = FocusClock.creditedSeconds(start: session.startTime, planned: session.plannedDuration, now: now)
        session.close(creditedSeconds: credited)
        session.endedEarly = credited < session.plannedDuration - 60
        // Same credit as End then tick: working on it again is coming back.
        // Raised on the task being ticked (the caller's copy), before the
        // caller asks the pet for its cheer. Only here or in end(), never
        // both: once a session has ended there is nothing left to end. Not
        // again for a session an Undo let run on (its tick already counted).
        if returnCredit.countsReturn(endingSession: session.id) {
            task.incrementReturn()
        }
        try? session.modelContext?.save()
        appState.activeFocusSession = nil
        companion.reactToFocusEnd()
        return session
    }

    /// The running session, when it is on this task (by id).
    static func sessionFocusing(on task: TaskItem, appState: AppState = .shared) -> FocusSession? {
        guard let session = appState.activeFocusSession, session.task?.id == task.id else { return nil }
        return session
    }

    /// Undo of a capture that ticked the task a running session was on (so
    /// endIfFocusing ended it): the session runs on, open again with its own
    /// start and plan. The return that tick counted stays counted (the pet's
    /// tally only goes up), and ending the session later does not count it
    /// again (returnCredit). Only when no other session runs now and this one
    /// still exists; otherwise it stays ended, as credited, and nothing points
    /// at it. Returns true when it runs again.
    @discardableResult
    static func resumeAfterUndo(_ session: FocusSession,
                                appState: AppState = .shared, companion: CompanionService = .shared) -> Bool {
        let gone = session.isDeleted || session.modelContext == nil
        guard FocusClock.canResumeAfterUndo(sessionGone: gone, sessionOpen: session.endTime == nil,
                                            otherRunning: appState.activeFocusSession != nil) else { return false }
        session.endTime = nil
        session.actualDuration = 0
        session.completed = false
        session.endedEarly = false
        returnCredit.noteResumed(session.id)
        try? session.modelContext?.save()
        appState.activeFocusSession = session
        companion.reactToFocusStart()
        return true
    }

    /// Before every focus session is deleted (Delete all, Replace import):
    /// lets go of the running one first, so nothing (the menu bar reads its
    /// start time every few seconds) touches a deleted object. Also tells the
    /// views that hold a session (the Focus summary, the flexible timer
    /// sheet) to let go of theirs; they do it right away, before the delete.
    /// The menu bar's "Undo last capture" goes too: its undo holds tasks and
    /// maybe a session that are about to be deleted.
    @MainActor
    static func releaseActive(appState: AppState = .shared, companion: CompanionService = .shared) {
        NotificationCenter.default.post(name: .yapiSessionsWillBeDeleted, object: nil)
        RecentCapture.shared.set(nil)
        returnCredit.forgetAll()
        appState.focusTaskID = nil
        guard appState.activeFocusSession != nil else { return }
        appState.activeFocusSession = nil
        companion.reactToFocusEnd()
    }

    /// At launch: finds sessions with no end. The newest focus session is
    /// resumed if FocusClock says it could still be running; every other
    /// open session (focus or flexible timer) is closed with the time it is
    /// credited. After a normal quit the credit runs only to the quit time
    /// (see quitAtKey); after a crash, to now. Either way never past the plan.
    /// Nothing is deleted. Returns the resumed session, if any.
    @discardableResult
    static func recoverAtLaunch(context: ModelContext, appState: AppState, companion: CompanionService,
                                now: Date = Date(), defaults: UserDefaults = .standard) -> FocusSession? {
        var resumed: FocusSession?
        var changed = false
        let quitAt = defaults.object(forKey: quitAtKey) as? Date
        defer { defaults.removeObject(forKey: quitAtKey) }

        // Fetch all and filter here: #Predicate on optional dates is fragile.
        let focus = ((try? context.fetch(FetchDescriptor<FocusSession>())) ?? [])
            .filter { $0.endTime == nil }
            .sorted { $0.startTime > $1.startTime }
        for (index, session) in focus.enumerated() {
            let recovery = FocusClock.recover(start: session.startTime, planned: session.plannedDuration, now: now)
            if index == 0, recovery == .resume, appState.activeFocusSession == nil {
                resumed = session
                continue
            }
            let credited = FocusClock.creditedSeconds(start: session.startTime, planned: session.plannedDuration, now: now, quitAt: quitAt)
            session.close(creditedSeconds: credited)
            changed = true
        }

        // The flexible timer lives in a sheet, so nothing of it survives a
        // quit: an open one is always closed.
        let pomodoros = ((try? context.fetch(FetchDescriptor<PomodoroSession>())) ?? [])
            .filter { $0.endedAt == nil }
        for session in pomodoros {
            let credited = FocusClock.creditedSeconds(start: session.startedAt, planned: TimeInterval(session.plannedDuration), now: now, quitAt: quitAt)
            session.close(creditedSeconds: credited)
            changed = true
        }

        if changed { try? context.save() }
        if let resumed {
            appState.activeFocusSession = resumed
            companion.reactToFocusStart()
        }
        return resumed
    }
}

extension FocusSession {
    /// Closes a session nobody ended (quit or crash). The end time is when
    /// the credited time ran out, not now.
    func close(creditedSeconds seconds: TimeInterval) {
        let credited = max(0, seconds)
        endTime = startTime.addingTimeInterval(credited)
        actualDuration = credited
        // Unknown how it ended, so it is never marked as ended early.
        endedEarly = false
        completed = true
    }
}

extension PomodoroSession {
    /// Same as FocusSession.close: credited time, end time from the start.
    func close(creditedSeconds seconds: TimeInterval) {
        let credited = max(0, seconds)
        endedAt = startedAt.addingTimeInterval(credited)
        actualDuration = Int(credited)
        keptGoing = false
        completedFullDuration = actualDuration >= plannedDuration
    }
}
