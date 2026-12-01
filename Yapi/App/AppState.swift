import SwiftUI
import Combine

enum MainSection: String, CaseIterable, Identifiable, Hashable {
    case today, focus, journal, patterns
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return Copy.sectionToday
        case .focus: return Copy.sectionFocus
        case .journal: return Copy.sectionJournal
        case .patterns: return Copy.sectionPatterns
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.horizon"
        case .focus: return "timer"
        case .journal: return "waveform"
        case .patterns: return "chart.bar.xaxis"
        }
    }
}

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selectedSection: MainSection = .today
    /// Shown once per launch after a gap of 2+ days. Never says how long.
    @Published var showingReturnCard: Bool = false
    @Published var activeFocusSession: FocusSession?
    /// Task picked from the timeline/menu bar to focus on.
    @Published var focusTaskID: UUID?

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

    func startFocus(on task: TaskItem?) {
        focusTaskID = task?.id
        selectedSection = .focus
    }
}
