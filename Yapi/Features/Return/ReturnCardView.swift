import SwiftUI
import SwiftData

/// Shown after a gap of 2+ days. Never says how long you were away, never
/// counts what was missed. Just: good to see you, here are (at most) three things.
struct ReturnCardView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService
    @AppStorage(CompanionService.enabledKey) private var showPet = true

    @State private var topTasks: [TaskItem] = []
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
                if showPet {
                    Text(PetMood.happy.emoji).font(.system(size: 34))
                }
            }

            if topTasks.isEmpty {
                Text(Copy.noTasksOnReturn)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                VStack(spacing: DesignTokens.Spacing.sm) {
                    ForEach(topTasks) { task in
                        ReturnTaskRow(task: task) { loadTopTasks() }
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
            loadTopTasks()
            companion.reactToReturn()
        }
    }

    private func loadTopTasks() {
        topTasks = (try? RankingService().getTopTasksForReturn(from: modelContext)) ?? []
    }
}

struct ReturnTaskRow: View {
    let task: TaskItem
    let onChange: () -> Void
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState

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
                task.complete()
                try? modelContext.save()
                onChange()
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
