import SwiftUI
import SwiftData

/// Weekly review, about five minutes: a kind look at last week, then up to
/// three things for this week. Nothing about what didn't happen.
/// Opened only by him (Patterns, the menu bar More row, or yapi://weekly-review).
struct WeeklyReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var tasks: [TaskItem]
    @Query private var habits: [Habit]
    @Query(sort: \WeeklyPlan.weekStartDate, order: .reverse) private var plans: [WeeklyPlan]

    @State private var intentions = ["", "", ""]
    @State private var loaded = false

    var body: some View {
        let data = WeeklyReviewService.gatherReviewData(tasks: tasks, habits: habits, plans: plans)
        let suggestions = WeeklyReviewService.suggestFocusAreas(from: data)

        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text(Copy.weeklyReviewTitle)
                    .font(DesignTokens.Typography.title2)

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    SectionHeader(title: Copy.weeklyReviewLastWeek)
                    Text(WeeklyReviewService.encouragingSummary(for: data))
                        .font(DesignTokens.Typography.body)
                    if let last = data.lastWeekPlan, !last.intentions.isEmpty {
                        ForEach(last.intentions, id: \.self) { item in
                            Text("· " + item)
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    SectionHeader(title: Copy.weeklyReviewPrompt, subtitle: Copy.weeklyReviewHelp)
                    TextField(Copy.weeklyReviewIntention1, text: $intentions[0])
                        .textFieldStyle(.roundedBorder)
                    TextField(Copy.weeklyReviewIntention2, text: $intentions[1])
                        .textFieldStyle(.roundedBorder)
                    TextField(Copy.weeklyReviewIntention3, text: $intentions[2])
                        .textFieldStyle(.roundedBorder)
                }

                if !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                        Text(Copy.weeklyReviewSuggestions)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                if let slot = intentions.firstIndex(where: { $0.isEmpty }) {
                                    intentions[slot] = suggestion
                                }
                            } label: {
                                Label(suggestion, systemImage: "plus.circle")
                                    .font(DesignTokens.Typography.callout)
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .disabled(!intentions.contains(where: { $0.isEmpty }) || intentions.contains(suggestion))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()
                }

                HStack {
                    Button(Copy.weeklyReviewSkip) { dismiss() }
                        .buttonStyle(SoftButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(Copy.weeklyReviewSave) { save(data) }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(cleaned.isEmpty)
                }
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .frame(width: 460, height: 520)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let existing = plans.first(where: { Calendar.current.isDate($0.weekStartDate, inSameDayAs: data.currentWeekStart) }) {
                for (i, item) in existing.intentions.prefix(3).enumerated() { intentions[i] = item }
            }
        }
    }

    private var cleaned: [String] {
        intentions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private func save(_ data: WeeklyReviewService.ReviewData) {
        if let existing = plans.first(where: { Calendar.current.isDate($0.weekStartDate, inSameDayAs: data.currentWeekStart) }) {
            existing.intentions = cleaned
        } else {
            let plan = WeeklyPlan(weekStartDate: data.currentWeekStart, intentions: cleaned)
            plan.lastWeekReflection = WeeklyReviewService.encouragingSummary(for: data)
            modelContext.insert(plan)
        }
        try? modelContext.save()
        dismiss()
    }
}
