import SwiftUI
import SwiftData

/// Time estimation practice: gentle weekly insight
struct TimeEstimationInsightView: View {
    @Query private var tasks: [TaskItem]
    
    var body: some View {
        let records = TimeEstimationTracker.gatherRecords(from: tasks, weeks: 1)
        let insight = TimeEstimationTracker.weeklyInsight(from: records)
        
        VStack(alignment: .leading, spacing: 12) {
            Label(Copy.estimateInsightTitle, systemImage: "clock")
                .font(DesignTokens.Typography.title3)
            
            if let insight = insight {
                Text(String(format: Copy.estimateInsightSummary, insight.totalEstimates, insight.ratioText))
                    .font(DesignTokens.Typography.body)
                
                Text(insight.encouragement)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.accent)
                
                Text(Copy.estimateInsightNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(Copy.estimateInsightNone)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
        .padding()
        .background(DesignTokens.Colors.cardBackground)
        .cornerRadius(DesignTokens.Layout.cornerRadius)
    }
}

/// Quick estimate entry when starting a task
struct EstimateEntryView: View {
    let task: TaskItem
    let onEstimate: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 30
    
    var body: some View {
        VStack(spacing: 16) {
            Text(Copy.estimatePrompt)
                .font(DesignTokens.Typography.title3)
            
            HStack(spacing: 12) {
                ForEach([15, 30, 45, 60], id: \.self) { min in
                    Button {
                        minutes = min
                    } label: {
                        Text(String(format: Copy.estimateMinutes, min))
                            .font(DesignTokens.Typography.callout)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(minutes == min ? DesignTokens.Colors.accent : DesignTokens.Colors.cardBackground)
                            .foregroundStyle(minutes == min ? .white : DesignTokens.Colors.textPrimary)
                            .cornerRadius(DesignTokens.Layout.cornerRadius)
                    }
                    .buttonStyle(.plain)
                }
            }
            
            Stepper(String(format: Copy.estimateMinutes, minutes), value: $minutes, in: 5...180, step: 5)
            
            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(.plain)
                Spacer()
                Button(Copy.estimateStarted) {
                    task.estimatedMinutes = minutes
                    task.estimateRecordedAt = Date()
                    onEstimate(minutes)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 400)
    }
}
