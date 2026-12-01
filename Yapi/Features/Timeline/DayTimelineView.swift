import SwiftUI
import SwiftData

/// One vertical day, with a clear Now line. No calendar grid, no red.
/// Named `DayTimelineView` so it never shadows SwiftUI's own `TimelineView`.
struct DayTimelineView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState

    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting },
           sort: \TaskItem.scheduledTime)
    private var openTasks: [TaskItem]

    @Query(filter: #Predicate<TaskItem> { $0.completed },
           sort: \TaskItem.completedAt, order: .reverse)
    private var doneTasks: [TaskItem]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
    }

    private func content(now: Date) -> some View {
        let timedToday = openTasks.filter { $0.scheduledTime != nil && $0.isOn(day: now) }
            .sorted { ($0.scheduledTime ?? now) < ($1.scheduledTime ?? now) }
        let earlier = timedToday.filter { ($0.endTime ?? now) <= now }
        let later = timedToday.filter { ($0.endTime ?? now) > now }
        // Untimed tasks are never invisible: today's plus anything captured
        // today without a day sit in "Any time today".
        let capturedToday: (TaskItem) -> Bool = { Calendar.current.isDate($0.createdAt, inSameDayAs: now) }
        let anyTimeToday = openTasks.filter { $0.scheduledTime == nil && ($0.isOn(day: now) || ($0.day == nil && capturedToday($0))) }
            .sorted { $0.createdAt > $1.createdAt }
        let slipped = openTasks.filter { task in
            guard let day = task.day else { return false }
            return day < Calendar.current.startOfDay(for: now)
        }
        let upcoming = openTasks.filter { task in
            guard let day = task.day else { return false }
            return day > Calendar.current.startOfDay(for: now)
        }
        let someday = openTasks.filter { $0.day == nil && !capturedToday($0) }
        let doneToday = doneTasks.filter { task in
            guard let at = task.completedAt else { return false }
            return Calendar.current.isDate(at, inSameDayAs: now)
        }

        return ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                if appState.showingReturnCard {
                    ReturnCardView(onDismiss: {
                        withAnimation(DesignTokens.Animation.gentle) { appState.showingReturnCard = false }
                    })
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                header(now: now)

                // The river
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    ForEach(earlier) { task in
                        TimelineTaskRow(task: task, now: now)
                    }
                    NowLineView(now: now)
                    if later.isEmpty && earlier.isEmpty {
                        Text(Copy.timelineNoTimed)
                            .font(DesignTokens.Typography.callout)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .padding(.leading, 74)
                            .padding(.vertical, DesignTokens.Spacing.sm)
                    }
                    ForEach(later) { task in
                        TimelineTaskRow(task: task, now: now)
                    }
                }

                if !anyTimeToday.isEmpty || !slipped.isEmpty {
                    pebbleSection(title: Copy.timelineAnyTime, subtitle: slipped.isEmpty ? nil : Copy.timelineSlippedNote, tasks: slipped + anyTimeToday)
                }
                if !upcoming.isEmpty {
                    upcomingSection(upcoming)
                }
                if !someday.isEmpty {
                    pebbleSection(title: Copy.timelineSomeday, subtitle: nil, tasks: someday)
                }
                if !doneToday.isEmpty {
                    doneSection(doneToday)
                }
            }
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func header(now: Date) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.timelineTitle)
                    .font(DesignTokens.Typography.hero)
                Text(Format.longDay(now))
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Button {
                AppDelegate.shared?.showCapturePanel()
            } label: {
                Label(Copy.menuBarQuickCapture, systemImage: "plus")
            }
            .buttonStyle(SoftButtonStyle())
            .help(Copy.captureHotkeyHint)
        }
    }

    private func pebbleSection(title: String, subtitle: String?, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: title, subtitle: subtitle)
            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                ForEach(tasks) { task in
                    TaskPebble(task: task)
                }
            }
        }
    }

    private func upcomingSection(_ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.timelineUpcoming)
            ForEach(tasks.prefix(6)) { task in
                HStack {
                    Circle().fill(DesignTokens.Colors.folder(task.inferredFolder)).frame(width: 6, height: 6)
                    Text(task.title)
                        .font(DesignTokens.Typography.callout)
                    Spacer()
                    Text(Format.when(day: task.scheduledDate, time: task.scheduledTime) ?? "")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .taskContextMenu(task)
            }
            if tasks.count > 6 {
                Text(String(format: Copy.timelineMoreLater, tasks.count - 6))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
        }
        .glassCard()
    }

    private func doneSection(_ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.timelineDoneToday)
            ForEach(tasks) { task in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(DesignTokens.Colors.success)
                    Text(task.title)
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Spacer()
                    Button(Copy.taskUndo) {
                        task.reopen()
                        try? modelContext.save()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
        }
    }
}

// MARK: - Row

struct TimelineTaskRow: View {
    let task: TaskItem
    let now: Date
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    private var isPast: Bool { (task.endTime ?? now) <= now }
    private var isNow: Bool {
        guard let start = task.scheduledTime, let end = task.endTime else { return false }
        return start <= now && now < end
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            VStack(alignment: .trailing, spacing: 2) {
                if let start = task.scheduledTime {
                    Text(Format.time(start))
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(isPast ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                    if task.durationWasStated {
                        Text(Format.minutes(task.duration))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                }
            }
            .frame(width: 58, alignment: .trailing)

            // Block height grows gently with duration: time you can see.
            RoundedRectangle(cornerRadius: 2)
                .fill(DesignTokens.Colors.folder(task.inferredFolder).opacity(isPast ? 0.35 : 0.9))
                .frame(width: 4, height: task.durationWasStated ? max(36, min(140, CGFloat(task.duration / 60) * 1.4)) : 36)

            VStack(alignment: .leading, spacing: 6) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(isPast ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                HStack(spacing: 6) {
                    if let folder = task.inferredFolder {
                        ChipView(text: folder, icon: DesignTokens.Colors.folderIcon(folder), color: DesignTokens.Colors.folder(folder))
                    }
                    ForEach(task.people) { person in
                        ChipView(text: person.name, icon: "person.fill", color: DesignTokens.Colors.friends)
                    }
                    if isNow, let end = task.endTime {
                        Text(String(format: Copy.menuBarLeft, Format.minutes(end.timeIntervalSince(now))))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.accent)
                    } else if !isPast, let start = task.scheduledTime {
                        Text(Format.relative(to: start, now: now))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                }
                if task.returnCount > 0 {
                    Text(String(format: Copy.taskReturns, task.returnCount))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.success)
                }
            }
            Spacer()
            Button {
                complete()
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(Copy.taskComplete)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous)
                .fill(isNow ? DesignTokens.Colors.accent.opacity(0.10) : Color.primary.opacity(isPast ? 0.02 : 0.04))
        )
        .opacity(isPast ? 0.75 : 1)
        .taskContextMenu(task)
    }

    private func complete() {
        withAnimation(DesignTokens.Animation.gentle) {
            task.complete()
        }
        NotificationService.shared.cancelReminders(for: task)
        try? modelContext.save()
        companion.reactToTaskCompletion(task)
    }
}

// MARK: - Now line

struct NowLineView: View {
    let now: Date

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text(Format.time(now))
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.accent)
                .frame(width: 58, alignment: .trailing)
            Circle()
                .fill(DesignTokens.Colors.accent)
                .frame(width: 10, height: 10)
                .shadow(color: DesignTokens.Colors.accent.opacity(0.5), radius: 4)
            Text(Copy.timelineNowLine)
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.accent)
            Rectangle()
                .fill(DesignTokens.Colors.accentGradient)
                .frame(height: 2)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Copy.timelineNowLine) \(Format.time(now))")
    }
}

// MARK: - Pebble (untimed task)

struct TaskPebble: View {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Circle()
                .fill(DesignTokens.Colors.folder(task.inferredFolder))
                .frame(width: 7, height: 7)
            Text(task.title)
                .font(DesignTokens.Typography.callout)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(1)
            Button {
                withAnimation(DesignTokens.Animation.gentle) { task.complete() }
                try? modelContext.save()
                companion.reactToTaskCompletion(task)
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(Copy.taskComplete)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(DesignTokens.Colors.hairline))
        .help(task.rawInput.isEmpty ? task.title : String(format: Copy.taskYouSaid, task.rawInput))
        .taskContextMenu(task)
    }
}

// MARK: - Shared context menu

private struct TaskContextMenu: ViewModifier {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(Copy.taskStartFocus) { appState.startFocus(on: task) }
            Button(task.markedAsHard ? Copy.taskUnmarkHard : Copy.taskMarkHard) {
                task.markedAsHard.toggle()
                save()
            }
            Button(Copy.taskThisEvening) {
                task.moveToThisEvening()
                NotificationService.shared.scheduleReminders(for: task)
                save()
            }
            Button(Copy.taskMoveToTomorrow) {
                task.moveToTomorrow()
                NotificationService.shared.scheduleReminders(for: task)
                save()
            }
            Button(Copy.taskRest) {
                task.isResting = true
                NotificationService.shared.cancelReminders(for: task)
                save()
            }
            Divider()
            Button(Copy.taskDelete) {
                NotificationService.shared.cancelReminders(for: task)
                modelContext.delete(task)
                save()
            }
        }
    }

    private func save() { try? modelContext.save() }
}

extension View {
    func taskContextMenu(_ task: TaskItem) -> some View {
        modifier(TaskContextMenu(task: task))
    }
}
