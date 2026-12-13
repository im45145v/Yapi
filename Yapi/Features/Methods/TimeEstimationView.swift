import SwiftUI
import SwiftData

/// Time estimation practice: a gentle summary for Patterns.
struct TimeEstimationInsightView: View {
    @Query private var tasks: [TaskItem]

    var body: some View {
        let records = TimeEstimationTracker.gatherRecords(from: tasks, weeks: 1)
        let insight = TimeEstimationTracker.weeklyInsight(from: records)

        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.estimateInsightTitle)
            if let insight {
                Text(String(format: Copy.estimateInsightSummary, insight.totalEstimates, insight.ratioText))
                    .font(DesignTokens.Typography.body)
                Text(insight.encouragement)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Text(Copy.estimateInsightNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(Copy.estimateInsightNone)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

/// "How long do you think?" When he finishes the task, Yapi notes the real time.
struct EstimateEntryView: View {
    let task: TaskItem
    var onEstimate: (Int) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 30
    /// His own finished tasks with a real time, for "Similar tasks took about".
    @Query(filter: #Predicate<TaskItem> { $0.completed && $0.actualMinutes > 0 })
    private var finished: [TaskItem]

    var body: some View {
        // Only a suggestion he can tap; nothing is set on the task by itself.
        let suggestion = TaskItem.suggestedMinutes(for: task.title, folder: task.inferredFolder, among: finished)

        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(Copy.estimatePrompt)
                .font(DesignTokens.Typography.title3)
            Text(task.title)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(1)
            Picker(Copy.estimatePrompt, selection: $minutes) {
                ForEach([15, 30, 45, 60], id: \.self) { m in
                    Text(String(format: Copy.estimateMinutes, m)).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Stepper(String(format: Copy.estimateMinutes, minutes), value: $minutes, in: 5...180, step: 5)
            if let suggestion {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    Text(String(format: Copy.durationSimilarTook, suggestion))
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Spacer()
                    Button(Copy.durationUseSuggestion) { minutes = suggestion }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(minutes == suggestion)
                }
            }
            Text(Copy.estimateInsightNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(Copy.estimateSave) {
                    task.estimatedMinutes = minutes
                    task.estimateRecordedAt = Date()
                    task.actualMinutes = 0
                    task.touch()
                    onEstimate(minutes)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 400)
        .onAppear { if task.estimatedMinutes > 0 { minutes = task.estimatedMinutes } }
    }
}
