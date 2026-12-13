import SwiftUI
import SwiftData
import Combine

enum MainSection: String, CaseIterable, Identifiable, Hashable {
    case today, list, calendar, habits, focus, journal, patterns
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return Copy.sectionToday
        case .list: return Copy.sectionList
        case .calendar: return Copy.sectionCalendar
        case .habits: return Copy.sectionHabits
        case .focus: return Copy.sectionFocus
        case .journal: return Copy.sectionJournal
        case .patterns: return Copy.sectionPatterns
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.horizon"
        case .list: return "list.bullet"
        case .calendar: return "calendar"
        case .habits: return "repeat"
        case .focus: return "timer"
        case .journal: return "waveform"
        case .patterns: return "chart.bar.xaxis"
        }
    }
}

enum CalendarMode: String, CaseIterable, Identifiable {
    case week, month
    var id: String { rawValue }
}

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selectedSection: MainSection = .today
    /// Set on the first visit after a gap of 2+ calendar days (checked at
    /// launch and on every visit, see noteEngagement). Stays until he presses
    /// Continue on the card. Never says how long.
    @Published var showingReturnCard: Bool = false
    @Published var activeFocusSession: FocusSession?
    /// Task picked from the timeline/menu bar to focus on.
    @Published var focusTaskID: UUID?
    /// The day Today shows. nil means today (and follows midnight).
    @Published var viewingDay: Date?
    /// Week or month, remembered while the app runs.
    @Published var calendarMode: CalendarMode = .month
    /// Opens the habit editor (new habit) when set.
    @Published var creatingHabit = false
    /// Opens the weekly review sheet in the main window. Only set by a click
    /// (Patterns, menu bar More) or yapi://weekly-review. Never on a schedule.
    @Published var showingWeeklyReview = false

    /// Last time he used Yapi (menu bar opened, main window shown, capture saved).
    private static let lastOpenedKey = "yapi.lastOpened"
    let previousOpen: Date?

    private init() {
        previousOpen = UserDefaults.standard.object(forKey: Self.lastOpenedKey) as? Date
        // Launch (often at login) isn't him using Yapi, so it only checks the
        // gap and records nothing. The first real visit records it.
        showingReturnCard = ReturnLogic.isReturn(lastEngaged: previousOpen, now: Date(), calendar: .current)
    }

    /// Call whenever he actually uses Yapi. Checks the gap against the last
    /// visit before recording this one, so a long absence while the app kept
    /// running (launch at login) still brings the welcome back card. Never
    /// opens a window: the card waits in Today for his next open. The first
    /// visit of each calendar day also lets stale undated tasks rest.
    func noteEngagement(now: Date = Date()) {
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: Self.lastOpenedKey) as? Date
        let calendar = Calendar.current
        if !showingReturnCard && ReturnLogic.isReturn(lastEngaged: last, now: now, calendar: calendar) {
            showingReturnCard = true
        }
        let firstToday = ReturnLogic.isFirstEngagementOfDay(lastEngaged: last, now: now, calendar: calendar)
        defaults.set(now, forKey: Self.lastOpenedKey)
        if firstToday { restStaleTasks(now: now) }
    }

    private func restStaleTasks(now: Date) {
        let work: @Sendable () -> Void = {
            MainActor.assumeIsolated {
                do {
                    try RankingService().autoRestStaleTasks(in: ModelStore.shared.mainContext, now: now)
                } catch {
                    ylog("Yapi: auto-rest failed \(error.localizedDescription)")
                }
            }
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async { work() }
        }
    }

    /// From the calendar: show that day's timeline.
    func openDay(_ day: Date) {
        viewingDay = Calendar.current.isDateInToday(day) ? nil : Calendar.current.startOfDay(for: day)
        selectedSection = .today
    }

    func startFocus(on task: TaskItem?) {
        focusTaskID = task?.id
        selectedSection = .focus
    }
}
