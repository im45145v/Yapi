import SwiftUI
import SwiftData

// Feature 5: Return after absence
// Welcome back card with top 3 tasks, no guilt
struct ReturnCardView: View {
    @Environment(\.modelContext) private var modelContext
    
    @State private var topTasks: [Task] = []
    let onDismiss: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            // Header
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text(Copy.returnTitle)
                    .font(DesignTokens.Typography.title1)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                
                Text(Copy.returnSubtitle)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
            
            // Top 3 tasks
            if topTasks.isEmpty {
                Text(Copy.noTasksOnReturn)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .padding(.vertical, DesignTokens.Spacing.xl)
            } else {
                VStack(spacing: DesignTokens.Spacing.md) {
                    ForEach(topTasks) { task in
                        ReturnTaskRow(task: task)
                    }
                }
            }
            
            // Continue button
            Button(action: onDismiss) {
                Text(Copy.continueButton)
                    .font(DesignTokens.Typography.bodyBold)
                    .frame(maxWidth: .infinity)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.accent)
                    .foregroundColor(.white)
                    .cornerRadius(DesignTokens.CornerRadius.md)
            }
            .buttonStyle(.plain)
        }
        .padding(DesignTokens.Spacing.xl)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.CornerRadius.lg)
        .shadow(radius: 8)
        .padding(.horizontal, DesignTokens.Spacing.xl)
        .onAppear {
            loadTopTasks()
        }
    }
    
    private func loadTopTasks() {
        let rankingService = RankingService()
        topTasks = (try? rankingService.getTopTasksForReturn(from: modelContext)) ?? []
    }
}

// Return task row
struct ReturnTaskRow: View {
    let task: Task
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            // Priority indicator
            Circle()
                .fill(priorityColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                
                if let scheduledDate = task.scheduledDate {
                    Text(formatDate(scheduledDate))
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
                
                // Return count (positive framing)
                if task.returnCount > 0 {
                    Text(String(format: Copy.taskReturns, task.returnCount))
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.success)
                }
            }
            
            Spacer()
            
            // Complete button
            Button(action: {
                task.complete()
                try? modelContext.save()
            }) {
                Image(systemName: "checkmark.circle")
                    .foregroundColor(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.background)
        .cornerRadius(DesignTokens.CornerRadius.md)
    }
    
    private var priorityColor: Color {
        if task.hasDeadline {
            return DesignTokens.Colors.warning
        } else if !task.people.isEmpty {
            return DesignTokens.Colors.friends
        } else {
            return DesignTokens.Colors.accent
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
}
