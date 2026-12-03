import SwiftUI

/// Behavioral activation: break a task into one tiny step under 2 minutes
struct TinyStepView: View {
    let task: TaskItem
    let onComplete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var step = ""
    @State private var moodBefore = 0
    @State private var moodAfter = 0
    @State private var showMoodAfter = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(Copy.tinyStepTitle)
                .font(DesignTokens.Typography.title3)
            
            Text(Copy.tinyStepPrompt)
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            
            TextField(Copy.tinyStepPlaceholder, text: $step)
                .textFieldStyle(.roundedBorder)
            
            if !showMoodAfter {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Copy.tinyStepMoodBefore)
                        .font(DesignTokens.Typography.caption)
                    
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { mood in
                            Button {
                                moodBefore = mood
                                showMoodAfter = true
                            } label: {
                                Text("\(mood)")
                                    .frame(width: 40, height: 40)
                                    .background(moodBefore == mood ? DesignTokens.Colors.accent : DesignTokens.Colors.cardBackground)
                                    .foregroundStyle(moodBefore == mood ? .white : DesignTokens.Colors.textPrimary)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Copy.tinyStepMoodAfter)
                        .font(DesignTokens.Typography.caption)
                    
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { mood in
                            Button {
                                moodAfter = mood
                                saveStep()
                            } label: {
                                Text("\(mood)")
                                    .frame(width: 40, height: 40)
                                    .background(moodAfter == mood ? DesignTokens.Colors.accent : DesignTokens.Colors.cardBackground)
                                    .foregroundStyle(moodAfter == mood ? .white : DesignTokens.Colors.textPrimary)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            
            Text(Copy.tinyStepHelp)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(.plain)
                Spacer()
                if !step.isEmpty && !showMoodAfter {
                    Button(Copy.tinyStepComplete) {
                        showMoodAfter = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding()
        .frame(width: 420)
    }
    
    private func saveStep() {
        task.tinyNextStep = step
        task.tinyStepMoodBefore = moodBefore
        task.tinyStepMoodAfter = moodAfter
        task.tinyStepCompletedAt = Date()
        task.stuckMarkedAt = task.stuckMarkedAt ?? Date()
        onComplete()
        dismiss()
    }
}
