import SwiftUI
import SwiftData

/// CBT thought check for procrastination
struct ThoughtCheckView: View {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var worry = ""
    @State private var kinderThought = ""
    @State private var smallestStep = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(Copy.thoughtCheckTitle)
                .font(DesignTokens.Typography.title3)
            
            Text(Copy.thoughtCheckPrompt)
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.thoughtCheckWorry)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.thoughtCheckWorryPlaceholder, text: $worry, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.thoughtCheckKinder)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.thoughtCheckKinderPlaceholder, text: $kinderThought, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.thoughtCheckSmallest)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.thoughtCheckSmallestPlaceholder, text: $smallestStep)
                    .textFieldStyle(.roundedBorder)
            }
            
            Text(Copy.thoughtCheckHelp)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(Copy.thoughtCheckSave) {
                    saveThoughtCheck()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(worry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 460)
    }
    
    private func saveThoughtCheck() {
        let entry = ThoughtCheckEntry(
            aboutWhat: task.title,
            worry: worry,
            kinderThought: kinderThought,
            smallestStep: smallestStep
        )
        modelContext.insert(entry)
        // The smallest step doubles as the task's tiny next step if it has none.
        let step = smallestStep.trimmingCharacters(in: .whitespacesAndNewlines)
        if !step.isEmpty && task.tinyNextStep.isEmpty {
            task.tinyNextStep = step
            task.touch()
        }
        try? modelContext.save()
        dismiss()
    }
}
