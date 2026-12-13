import SwiftUI
import SwiftData

/// Shown after a gap of 2+ days. Never says how long you were away, never
/// counts what was missed. Just: good to see you, here are (at most) three things.
/// Today ranks the tasks from its own open tasks and passes them in, so a
/// task ticked anywhere in Today leaves the card at once. The pet's face is
/// not repeated here: the sidebar pet says hello.
struct ReturnCardView: View {
    @EnvironmentObject var companion: CompanionService

    /// At most three, ranked by RankingService.topTasksForReturn(in:).
    let topTasks: [TaskItem]
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Copy.returnTitle)
                        .font(DesignTokens.Typography.title2)
                    Text(Copy.returnSubtitle)
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer()
            }

            if topTasks.isEmpty {
                Text(Copy.noTasksOnReturn)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                VStack(spacing: DesignTokens.Spacing.sm) {
                    ForEach(topTasks) { task in
                        ReturnTaskRow(task: task)
                    }
                }
            }

            HStack {
                Text(Copy.returnRestNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                Spacer()
                Button(Copy.continueButton, action: onDismiss)
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 140)
            }
        }
        .glassCard(radius: DesignTokens.CornerRadius.xl, padding: DesignTokens.Spacing.lg)
        .onAppear {
            // Once per return; a hello already on its way is left alone.
            companion.reactToReturn()
        }
    }
}

struct ReturnTaskRow: View {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService

    var body: some View {
        HStack(alignment: .center, spacing: DesignTokens.Spacing.md) {
            Circle()
                .fill(DesignTokens.Colors.folder(task.inferredFolder))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                HStack(spacing: 8) {
                    if !task.people.isEmpty {
                        Text(String(format: Copy.returnPeopleWaiting, task.people.map(\.name).joined(separator: ", ")))
                    }
                    if task.returnCount > 0 {
                        Text(String(format: Copy.taskReturns, task.returnCount))
                            .foregroundStyle(DesignTokens.Colors.success)
                    }
                }
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            }

            Spacer()

            Button(Copy.returnFirstStep) {
                task.incrementReturn()
                try? modelContext.save()
                appState.startFocus(on: task)
            }
            .buttonStyle(SoftButtonStyle())

            Button {
                // The same tick as the river: reminders, pet, time learned, tally once.
                TimelineTaskRow.complete(task, context: modelContext, companion: companion)
            } label: {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(Copy.taskComplete)
            .accessibilityLabel(Copy.taskComplete)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md))
    }
}
