import SwiftUI
import SwiftData

/// Weekly review: pick 3 things for the week, no guilt
struct WeeklyReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var tasks: [TaskItem]
    @Query private var habits: [Habit]
    @Query(sort: \WeeklyPlan.weekStartDate, order: .reverse) private var plans: [WeeklyPlan]
    
    @State private var intention1 = ""
    @State private var intention2 = ""
    @State private var intention3 = ""
    
    var body: some View {
        let reviewData = WeeklyReviewService.gatherReviewData(
            tasks: tasks,
            habits: habits,
            plans: plans
        )
        
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(Copy.weeklyReviewTitle)
                    .font(DesignTokens.Typography.title2)
                
                if !reviewData.lastWeekTasks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Copy.weeklyReviewLastWeek)
                            .font(DesignTokens.Typography.title3)
                        
                        Text(WeeklyReviewService.encouragingSummary(for: reviewData))
                            .font(DesignTokens.Typography.body)
                            .foregroundStyle(DesignTokens.Colors.accent)
                    }
                    .padding()
                    .background(DesignTokens.Colors.cardBackground)
                    .cornerRadius(DesignTokens.Layout.cornerRadius)
                }
                
                VStack(alignment: .leading, spacing: 12) {
                    Text(Copy.weeklyReviewPrompt)
                        .font(DesignTokens.Typography.title3)
                    
                    Text(Copy.weeklyReviewHelp)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    TextField(Copy.weeklyReviewIntention1, text: $intention1)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField(Copy.weeklyReviewIntention2, text: $intention2)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField(Copy.weeklyReviewIntention3, text: $intention3)
                        .textFieldStyle(.roundedBorder)
                }
                
                let suggestions = WeeklyReviewService.suggestFocusAreas(from: reviewData)
                if !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Suggestions")
                            .font(DesignTokens.Typography.callout)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                        
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                if intention1.isEmpty {
                                    intention1 = suggestion
                                } else if intention2.isEmpty {
                                    intention2 = suggestion
                                } else if intention3.isEmpty {
                                    intention3 = suggestion
                                }
                            } label: {
                                Text("• \(suggestion)")
                                    .font(DesignTokens.Typography.caption)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    .background(DesignTokens.Colors.cardBackground)
                    .cornerRadius(DesignTokens.Layout.cornerRadius)
                }
                
                HStack {
                    Button(Copy.weeklyReviewSkip) { dismiss() }
                        .buttonStyle(.plain)
                    
                    Spacer()
                    
                    Button(Copy.weeklyReviewSave) {
                        savePlan(reviewData: reviewData)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(intention1.isEmpty && intention2.isEmpty && intention3.isEmpty)
                }
            }
            .padding(20)
        }
        .frame(width: 480, height: 600)
        .onAppear {
            loadExistingPlan(reviewData: reviewData)
        }
    }
    
    private func loadExistingPlan(reviewData: WeeklyReviewService.ReviewData) {
        if let existing = plans.first(where: { plan in
            Calendar.current.isDate(plan.weekStartDate, equalTo: reviewData.currentWeekStart, toGranularity: .day)
        }) {
            intention1 = existing.intentions.count > 0 ? existing.intentions[0] : ""
            intention2 = existing.intentions.count > 1 ? existing.intentions[1] : ""
            intention3 = existing.intentions.count > 2 ? existing.intentions[2] : ""
        }
    }
    
    private func savePlan(reviewData: WeeklyReviewService.ReviewData) {
        var intentions: [String] = []
        if !intention1.isEmpty { intentions.append(intention1) }
        if !intention2.isEmpty { intentions.append(intention2) }
        if !intention3.isEmpty { intentions.append(intention3) }
        
        if let existing = plans.first(where: { plan in
            Calendar.current.isDate(plan.weekStartDate, equalTo: reviewData.currentWeekStart, toGranularity: .day)
        }) {
            existing.intentions = intentions
        } else {
            let plan = WeeklyPlan(
                weekStartDate: reviewData.currentWeekStart,
                intentions: intentions
            )
            if let lastPlan = reviewData.lastWeekPlan {
                plan.lastWeekReflection = WeeklyReviewService.encouragingSummary(for: reviewData)
            }
            modelContext.insert(plan)
        }
        
        try? modelContext.save()
        dismiss()
    }
}
