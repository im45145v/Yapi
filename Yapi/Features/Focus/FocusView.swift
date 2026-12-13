import SwiftUI
import SwiftData

/// Solo body-doubling: the pet sits with you, time drains visibly, ending
/// early is fine. (Remote "work with a friend" sessions are deliberately not built.)
struct FocusView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService
    @AppStorage(CompanionService.enabledKey) private var showPet = true

    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting },
           sort: \TaskItem.lastTouchedAt, order: .reverse)
    private var openTasks: [TaskItem]

    @State private var intent = ""
    @State private var selectedDuration: TimeInterval = 25 * 60
    @State private var selectedTaskID: UUID?
    @State private var summary: FocusSession?
    @State private var showingFlexibleTimer = false

    private var selectedTask: TaskItem? {
        openTasks.first { $0.id == selectedTaskID }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.xl) {
                if let session = appState.activeFocusSession {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        activeView(session: session, now: context.date)
                    }
                } else if let summary {
                    summaryView(summary)
                } else {
                    startView
                }
            }
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showingFlexibleTimer) {
            PomodoroView(task: selectedTask)
        }
        .onAppear(perform: syncSelection)
        .onChange(of: appState.focusTaskID) { _, _ in syncSelection() }
    }

    private func syncSelection() {
        if let id = appState.focusTaskID {
            selectedTaskID = id
            summary = nil
        }
    }

    // MARK: - Start

    private var startView: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            if showPet { CompanionPetView(mood: .curious) }

            Text(Copy.focusStart)
                .font(DesignTokens.Typography.title2)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Picker(Copy.focusTaskPicker, selection: $selectedTaskID) {
                    Text(Copy.focusNoTask).tag(UUID?.none)
                    ForEach(openTasks) { task in
                        Text(task.title).lineLimit(1).tag(UUID?.some(task.id))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(Copy.focusIntent)
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    TextField(Copy.focusIntentPlaceholder, text: $intent)
                        .textFieldStyle(.plain)
                        .font(DesignTokens.Typography.body)
                        .padding(10)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm))
                        .onSubmit(startSession)
                    Text(Copy.focusIntentHint)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }

                Picker(Copy.focusDuration, selection: $selectedDuration) {
                    ForEach([10, 25, 45, 60], id: \.self) { minutes in
                        Text(Format.minutes(TimeInterval(minutes * 60))).tag(TimeInterval(minutes * 60))
                    }
                }
                .pickerStyle(.segmented)
            }
            .glassCard()

            Button(Copy.focusBegin, action: startSession)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)

            // Shorter, looser timer with a body double and a check-in.
            Button(Copy.pomodoroOpen) { showingFlexibleTimer = true }
                .buttonStyle(SoftButtonStyle())
        }
    }

    // MARK: - Active

    private func activeView(session: FocusSession, now: Date) -> some View {
        let elapsed = now.timeIntervalSince(session.startTime)
        let remaining = max(0, session.plannedDuration - elapsed)
        let fraction = session.plannedDuration > 0 ? remaining / session.plannedDuration : 0

        return VStack(spacing: DesignTokens.Spacing.lg) {
            if showPet { CompanionPetView(mood: .working) }

            Text(remaining > 0 ? Copy.focusInProgress : Copy.focusTimeUp)
                .font(DesignTokens.Typography.title2)

            if !session.intent.isEmpty {
                Text(session.intent)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            // Visual timer: a wedge that drains, so time is seen, not calculated.
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.06), lineWidth: 18)
                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(DesignTokens.Colors.accentGradient, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(DesignTokens.Animation.easeOut(0.8), value: fraction)
                VStack(spacing: 2) {
                    Text(Format.clock(remaining))
                        .font(DesignTokens.Typography.timer)
                    Text(Copy.focusRemaining)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }
            .frame(width: 220, height: 220)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.a11yTimeLeft)
            .accessibilityValue(Format.spokenMinutes(remaining))

            HStack(spacing: DesignTokens.Spacing.md) {
                Button(Copy.focusAddFive) {
                    session.plannedDuration += 5 * 60
                    try? modelContext.save()
                }
                .buttonStyle(SoftButtonStyle())
                Button(Copy.focusEnd) { endSession(session, now: now) }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.textSecondary))
            }

            Text(Copy.focusEndEarly)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
        }
    }

    // MARK: - Summary

    private func summaryView(_ session: FocusSession) -> some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            if showPet { CompanionPetView(mood: .happy) }
            Text(String(format: Copy.focusSummary, session.actualDurationFormatted))
                .font(DesignTokens.Typography.title2)
            Text(Copy.focusSummaryNoJudgment)
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            if let task = session.task, !task.completed {
                HStack(spacing: DesignTokens.Spacing.md) {
                    Button(Copy.focusMarkDone) {
                        task.complete()
                        try? modelContext.save()
                        companion.reactToTaskCompletion(task)
                        summary = nil
                    }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.success))
                    Button(Copy.focusAnotherRound) {
                        selectedTaskID = task.id
                        summary = nil
                    }
                    .buttonStyle(SoftButtonStyle())
                }
            }

            Button(Copy.focusDone) { summary = nil }
                .buttonStyle(.plain)
                .font(DesignTokens.Typography.bodyBold)
                .foregroundStyle(DesignTokens.Colors.accent)
        }
    }

    // MARK: - Logic

    private func startSession() {
        let task = selectedTask
        let trimmed = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = FocusSession(task: task, intent: trimmed.isEmpty ? (task?.title ?? "") : trimmed, plannedDuration: selectedDuration)
        modelContext.insert(session)
        task?.touch()
        try? modelContext.save()
        appState.activeFocusSession = session
        appState.focusTaskID = nil
        companion.reactToFocusStart()
        intent = ""
    }

    private func endSession(_ session: FocusSession, now: Date) {
        session.end(early: now.timeIntervalSince(session.startTime) < session.plannedDuration - 60)
        session.task?.incrementReturn() // working on it again = coming back, which counts
        try? modelContext.save()
        appState.activeFocusSession = nil
        companion.reactToFocusEnd()
        summary = session
    }
}
