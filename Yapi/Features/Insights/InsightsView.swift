import SwiftUI
import SwiftData

// Feature 8: Local usage tracking (stub with thin core)
// Opt-in, local-only, non-judgmental observations
struct InsightsView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var tracker = UsageTracker()
    
    @State private var insights: [UsageInsight] = []
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
                // Header
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Text(Copy.insightsTitle)
                        .font(DesignTokens.Typography.title1)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    Text(Copy.insightsPrivacy)
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.success)
                }
                .padding(.horizontal, DesignTokens.Spacing.xl)
                
                // Opt-in toggle
                Toggle(Copy.settingsUsageTracking, isOn: $tracker.isEnabled)
                    .toggleStyle(.switch)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.surface)
                    .cornerRadius(DesignTokens.CornerRadius.md)
                    .padding(.horizontal, DesignTokens.Spacing.xl)
                
                if tracker.isEnabled {
                    // Insights cards
                    if insights.isEmpty {
                        // Empty state
                        VStack(spacing: DesignTokens.Spacing.md) {
                            Image(systemName: "chart.bar")
                                .font(.system(size: 48))
                                .foregroundColor(DesignTokens.Colors.textTertiary)
                            
                            Text(Copy.insightsNoData)
                                .font(DesignTokens.Typography.body)
                                .foregroundColor(DesignTokens.Colors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DesignTokens.Spacing.xxl)
                    } else {
                        VStack(spacing: DesignTokens.Spacing.md) {
                            ForEach(insights) { insight in
                                InsightCard(insight: insight)
                            }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.xl)
                    }
                    
                    // Delete all data button
                    Button(Copy.insightsDeleteAll) {
                        deleteAllData()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.caption)
                    .foregroundColor(DesignTokens.Colors.warning)
                    .padding(.horizontal, DesignTokens.Spacing.xl)
                } else {
                    // Opt-in prompt
                    VStack(spacing: DesignTokens.Spacing.md) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 48))
                            .foregroundColor(DesignTokens.Colors.accent)
                        
                        Text(Copy.insightsOptIn)
                            .font(DesignTokens.Typography.body)
                            .foregroundColor(DesignTokens.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                        
                        Text(Copy.insightsPrivacy)
                            .font(DesignTokens.Typography.caption)
                            .foregroundColor(DesignTokens.Colors.success)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DesignTokens.Spacing.xxl)
                }
            }
            .padding(.vertical, DesignTokens.Spacing.xl)
        }
        .onAppear {
            loadInsights()
        }
    }
    
    private func loadInsights() {
        guard tracker.isEnabled else { return }
        
        insights = (try? tracker.getInsights(from: modelContext, days: 7)) ?? []
    }
    
    private func deleteAllData() {
        let descriptor = FetchDescriptor<UsageSample>()
        if let samples = try? modelContext.fetch(descriptor) {
            for sample in samples {
                modelContext.delete(sample)
            }
            try? modelContext.save()
        }
        insights = []
    }
}

// Insight card
struct InsightCard: View {
    let insight: UsageInsight
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Image(systemName: iconName)
                    .foregroundColor(DesignTokens.Colors.accent)
                
                Text(insight.title)
                    .font(DesignTokens.Typography.bodyBold)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
            }
            
            Text(insight.observation)
                .font(DesignTokens.Typography.body)
                .foregroundColor(DesignTokens.Colors.textSecondary)
        }
        .padding(DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.CornerRadius.md)
    }
    
    private var iconName: String {
        switch insight.type {
        case .pattern: return "sparkles"
        case .topApp: return "app.fill"
        case .recovery: return "arrow.triangle.2.circlepath"
        }
    }
}
