import SwiftUI
import SwiftData

/// The calm main window: a slim sidebar and one thing at a time.
struct MainView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService
    @AppStorage(CompanionService.enabledKey) private var showPet = true

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                List(MainSection.allCases, selection: Binding(
                    get: { Optional(appState.selectedSection) },
                    set: { if let value = $0 { appState.selectedSection = value } }
                )) { section in
                    Label(section.title, systemImage: section.icon)
                        .font(DesignTokens.Typography.body)
                        .tag(section)
                }
                .listStyle(.sidebar)

                if showPet {
                    VStack(spacing: 4) {
                        Text(companion.currentMood.emoji)
                            .font(.system(size: 34))
                            .accessibilityHidden(true)
                        Text(companion.currentMessage)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                        PetTallyLine()
                            .padding(.top, 2)
                    }
                    .padding(.horizontal, DesignTokens.Spacing.sm)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DesignTokens.Spacing.md)
                    .accessibilityElement(children: .combine)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            ZStack {
                CalmBackground()
                detail
            }
        }
        .onAppear {
            appState.noteEngagement()
            companion.noteVisit()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            companion.noteVisit()
        }
        .sheet(isPresented: $appState.creatingHabit) {
            HabitEditorSheet(habit: nil)
        }
        .sheet(isPresented: $appState.showingWeeklyReview) {
            WeeklyReviewView()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch appState.selectedSection {
        case .today: DayTimelineView()
        case .list: TaskListView()
        case .calendar: CalendarView()
        case .habits: HabitsView()
        case .focus: FocusView()
        case .journal: JournalView()
        case .patterns: InsightsView()
        }
    }
}
