import SwiftUI
import SwiftData

/// What sits in the menu bar itself: an icon plus the next anchor, short.
struct MenuBarLabel: View {
    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting && $0.scheduledTime != nil },
           sort: \TaskItem.scheduledTime)
    private var timed: [TaskItem]

    var body: some View {
        let ranking = RankingService()
        let now = Date()
        if let current = ranking.currentTask(in: timed, now: now) {
            Label(Self.short(current.title), systemImage: "circle.inset.filled")
        } else if let next = ranking.nextTask(in: timed, now: now),
                  let start = next.scheduledTime,
                  start.timeIntervalSince(now) < 3 * 3600 {
            Label("\(Self.short(next.title)) · \(Format.relative(to: start, now: now))", systemImage: "circle.dotted")
        } else {
            Label(Copy.appName, systemImage: "circle.hexagongrid")
        }
    }

    static func short(_ text: String) -> String {
        text.count > 22 ? String(text.prefix(21)) + "…" : text
    }
}

/// The menu bar window: now, next, and one-click actions.
struct MenuBarContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService
    @AppStorage(CompanionService.enabledKey) private var showPet = true

    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting },
           sort: \TaskItem.scheduledTime)
    private var openTasks: [TaskItem]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        .padding(DesignTokens.Spacing.md)
        .frame(width: 320)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let ranking = RankingService()
        let current = ranking.currentTask(in: openTasks, now: now)
        let next = ranking.nextTask(in: openTasks, now: now)

        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text(Format.longDay(now))
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                if showPet {
                    Text(companion.currentMood.emoji)
                        .font(.system(size: 18))
                        .help(companion.currentMood.message)
                }
            }

            if appState.showingReturnCard {
                Label(Copy.menuBarWelcomeBack, systemImage: "sun.max")
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.accent)
            }

            if let current {
                anchorCard(title: current.title, label: Copy.menuBarNowLabel, task: current, now: now, isNow: true)
            }
            if let next {
                anchorCard(title: next.title, label: Copy.menuBarNextLabel, task: next, now: now, isNow: false)
            }
            if current == nil && next == nil {
                Text(Copy.menuBarNoTasks)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }

            Divider()

            VStack(spacing: 2) {
                MenuRow(title: Copy.menuBarQuickCapture, icon: "plus.circle", shortcut: Copy.hotkeyDisplay) {
                    AppDelegate.shared?.showCapturePanel()
                }
                MenuRow(title: Copy.menuBarOpenTimeline, icon: "sun.horizon") {
                    open(.today)
                }
                MenuRow(title: Copy.menuBarStartFocus, icon: "timer") {
                    appState.startFocus(on: current ?? next)
                    open(.focus)
                }
                MenuRow(title: Copy.menuBarJournal, icon: "waveform") {
                    open(.journal)
                }
            }

            Divider()

            HStack {
                SettingsLink {
                    Text(Copy.menuBarSettings)
                }
                .buttonStyle(.plain)
                .font(DesignTokens.Typography.callout)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                Button(Copy.menuBarQuit) { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
    }

    private func anchorCard(title: String, label: String, task: TaskItem, now: Date, isNow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(DesignTokens.Colors.folder(task.inferredFolder))
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                if let start = task.scheduledTime {
                    Text(isNow ? String(format: Copy.menuBarLeft, Format.minutes((task.endTime ?? start).timeIntervalSince(now)))
                               : Format.relative(to: start, now: now))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }
            Text(title)
                .font(DesignTokens.Typography.bodyBold)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(2)
            if isNow, let start = task.scheduledTime, let end = task.endTime {
                // Time made visible: how much of this block is left.
                let total = max(end.timeIntervalSince(start), 1)
                let left = max(0, min(1, end.timeIntervalSince(now) / total))
                ProgressView(value: left)
                    .tint(DesignTokens.Colors.accent)
            }
        }
        .glassCard(radius: DesignTokens.CornerRadius.md, padding: 12)
    }

    private func open(_ section: MainSection) {
        appState.selectedSection = section
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct MenuRow: View {
    let title: String
    let icon: String
    var shortcut: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .frame(width: 18)
                    .foregroundStyle(DesignTokens.Colors.accent)
                Text(title)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
            .font(DesignTokens.Typography.callout)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(hovering ? DesignTokens.Colors.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
