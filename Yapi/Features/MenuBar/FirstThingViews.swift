import SwiftUI
import SwiftData

/// The quiet evening row in the menu bar window: up to three open tasks to
/// pick as tomorrow's first thing, and "Not now". Shows only after the
/// evening hour set in Settings, and only when he turned it on. Folded to
/// its title line, so it names no task until he clicks the title.
struct FirstThingEveningRow: View {
    let suggestions: [TaskItem]
    let onPick: (TaskItem) -> Void
    let onNotNow: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(DesignTokens.Animation.gentle) { expanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "moon.stars")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.Colors.accent)
                            .accessibilityHidden(true)
                        Text(Copy.firstThingEveningTitle)
                            .font(DesignTokens.Typography.captionBold)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .lineLimit(1)
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                Button(Copy.firstThingNotNow, action: onNotNow)
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
            .help(Copy.firstThingEveningHelp)
            .padding(.bottom, expanded ? 2 : 0)
            if expanded {
                ForEach(suggestions) { task in
                    FirstThingChoiceRow(task: task) { onPick(task) }
                }
                .transition(.opacity)
            }
        }
        .padding(8)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// One task offered in the evening row. One click picks it.
private struct FirstThingChoiceRow: View {
    let task: TaskItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(DesignTokens.Colors.folder(task.inferredFolder))
                    .frame(width: 6, height: 6)
                Text(task.title)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(hovering ? DesignTokens.Colors.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Copy.firstThingPickHelp)
        .accessibilityLabel(task.title)
        .accessibilityHint(Copy.firstThingPickHelp)
        .onHover { hovering = $0 }
    }
}

/// Today's first thing at the top of Today, with its tiny step when it has one.
struct FirstThingCard: View {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Label(Copy.firstThingLabel, systemImage: "sunrise")
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.accent)
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                if let step = FirstThingStore.tinyStep(of: task) {
                    Text(Copy.taskTinyStep + ": " + step)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .lineLimit(2)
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
            .accessibilityLabel(Copy.taskComplete)
        }
        .glassCard()
        .taskContextMenu(task)
    }

    private func complete() {
        withAnimation(DesignTokens.Animation.gentle) {
            task.complete()
        }
        FirstThingStore.clearIfPicked(task)
        NotificationService.shared.cancelReminders(for: task)
        try? modelContext.save()
        companion.reactToTaskCompletion(task)
    }
}
