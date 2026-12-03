import SwiftUI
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
    /// Shown once per launch after a gap of 2+ days. Never says how long.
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

    private static let lastOpenedKey = "yapi.lastOpened"
    let previousOpen: Date?

    private init() {
        previousOpen = UserDefaults.standard.object(forKey: Self.lastOpenedKey) as? Date
        if let previousOpen {
            let gap = Calendar.current.dateComponents([.day], from: previousOpen, to: Date()).day ?? 0
            showingReturnCard = gap >= 2
        }
        markAppOpened()
    }

    /// Records "now" as the last visit. Doesn't hide a welcome-back already showing.
    func markAppOpened() {
        UserDefaults.standard.set(Date(), forKey: Self.lastOpenedKey)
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
