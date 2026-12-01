import Foundation

// All user-facing copy in one place
// Tone: calm, warm, plain sentences, no guilt, no moralizing
// Never: "lazy", "wasted", "failed", "behind", "procrastinated", "should"
// Always: continue (not restart), effort counts, permission explicit

enum Copy {
    // MARK: - Return Flow
    static let returnTitle = "Welcome back"
    static let returnSubtitle = "Here's what matters most right now"
    static let noTasksOnReturn = "You're all caught up. Take a breath."
    static let continueButton = "Continue"
    
    // MARK: - Capture
    static let captureTitle = "What's on your mind?"
    static let capturePlaceholder = "Type or speak..."
    static let captureButton = "Save"
    static let captureSpeechButton = "Speak"
    static let captureSpeechRecording = "Listening..."
    
    // MARK: - Tasks
    static let taskComplete = "Done"
    static let taskMarkHard = "This was hard"
    static let taskFirstStep = "Just start with..."
    static let taskMoveToTomorrow = "It's okay to move this to tomorrow"
    static let taskReturns = "You came back to this %d times" // Positive!
    
    // MARK: - Timeline
    static let timelineTitle = "Today"
    static let timelineNowLine = "Now"
    static let timelinePast = "Earlier"
    static let timelineUpcoming = "Coming up"
    static let timelineNoTasks = "No tasks scheduled"
    
    // MARK: - Focus Session
    static let focusStart = "Start focus session"
    static let focusIntent = "I'm going to..."
    static let focusInProgress = "You're working"
    static let focusEnd = "End session"
    static let focusEndEarly = "Ending early is okay"
    static let focusSummary = "You worked %@" // "12 minutes"
    static let focusSummaryNoJudgment = "Every bit counts"
    
    // MARK: - Companion Pet
    static let petCurious = "What are you working on?"
    static let petCheering = "You did it!"
    static let petNapping = "Resting peacefully"
    static let petWelcomeBack = "Good to see you again"
    static let petNoDecay = "Your companion never leaves"
    
    // MARK: - Insights
    static let insightsTitle = "Patterns"
    static let insightsOptIn = "Track app usage to see your patterns"
    static let insightsPrivacy = "Nothing leaves this Mac"
    static let insightsNoData = "Check back after a few days"
    static let insightsDeleteAll = "Delete all tracking data"
    
    // MARK: - Journal
    static let journalTitle = "Voice Notes"
    static let journalRecord = "Record"
    static let journalRecording = "Recording..."
    static let journalStop = "Stop"
    static let journalNoEntries = "No notes yet"
    static let journalDump = "This is a dump, not a metric"
    
    // MARK: - Settings
    static let settingsTitle = "Settings"
    static let settingsHotkey = "Quick capture hotkey"
    static let settingsLaunchAtLogin = "Launch at login"
    static let settingsNotifications = "Reminders"
    static let settingsUsageTracking = "Usage patterns (opt-in)"
    static let settingsParser = "Task parsing"
    static let settingsParserOnDevice = "On-device AI (preferred)"
    static let settingsParserRuleBased = "Rule-based (always available)"
    static let settingsParserRemote = "Remote API (optional)"
    static let settingsExportData = "Export all data"
    static let settingsDeleteAll = "Delete all data"
    static let settingsDeleteConfirm = "Are you sure? This cannot be undone."
    
    // MARK: - Permissions
    static let permissionMicrophone = "Yapi needs microphone access for voice capture"
    static let permissionNotifications = "Enable reminders to get gentle heads-up notifications"
    static let permissionAccessibility = "Accessibility permission needed for global hotkey"
    
    // MARK: - Errors
    static let errorGeneric = "Something went wrong"
    static let errorNoSpeech = "Speech recognition isn't available right now"
    static let errorParsing = "Couldn't parse that. It's saved anyway."
    
    // MARK: - Menu Bar
    static let menuBarNoTasks = "No tasks"
    static let menuBarNext = "Next: %@"
    static let menuBarNow = "Now: %@"
    static let menuBarQuickCapture = "Quick capture"
    static let menuBarOpenTimeline = "Open timeline"
    static let menuBarSettings = "Settings"
    static let menuBarQuit = "Quit Yapi"
}
