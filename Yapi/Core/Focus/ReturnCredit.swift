import Foundation

/// Coming back to a task counts once per focus session. Ticking the task a
/// session is on ends it and counts the return (FocusSessions.endIfFocusing).
/// Undo can let that session run on (FocusSessions.resumeAfterUndo); when it
/// ends again, by End or another tick, its return was already counted, so the
/// task's count and the pet's tally (which only goes up) are not raised a
/// second time.
///
/// Plain Foundation so LogicChecks can run it. Kept in memory only, so no
/// schema change.
struct ReturnCredit {
    private(set) var counted: Set<UUID> = []

    /// Undo let this session run on after its return was counted.
    mutating func noteResumed(_ sessionID: UUID) {
        counted.insert(sessionID)
    }

    /// Whether ending this session now counts as coming back.
    func countsReturn(endingSession sessionID: UUID) -> Bool {
        !counted.contains(sessionID)
    }

    /// Every session is about to be deleted (Delete all, Replace import).
    mutating func forgetAll() {
        counted.removeAll()
    }
}
