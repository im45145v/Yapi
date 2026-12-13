import SwiftUI

/// Behavioral activation: when a task feels stuck, pick one step under two
/// minutes. Mood before and after are optional (1 to 5), only for him.
struct TinyStepView: View {
    let task: TaskItem
    var onComplete: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var step = ""
    @State private var moodBefore = 0
    @State private var moodAfter = 0
    @State private var didStep = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(Copy.tinyStepTitle)
                .font(DesignTokens.Typography.title3)
            Text(task.title)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(1)

            if !didStep {
                Text(Copy.tinyStepPrompt)
                    .font(DesignTokens.Typography.body)
                TextField(Copy.tinyStepPlaceholder, text: $step)
                    .textFieldStyle(.roundedBorder)
                Text(Copy.tinyStepMoodBefore)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                MoodPicker(value: $moodBefore)
            } else {
                Text(Copy.tinyStepNice)
                    .font(DesignTokens.Typography.body)
                Text(Copy.tinyStepMoodAfter)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                MoodPicker(value: $moodAfter)
            }

            Text(Copy.tinyStepHelp)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if !didStep {
                    Button(Copy.tinyStepSave) { save(done: false) }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(trimmed.isEmpty)
                    Button(Copy.tinyStepComplete) { didStep = true }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(trimmed.isEmpty)
                } else {
                    Button(Copy.tinyStepFinish) { save(done: true) }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 420)
        .onAppear { step = task.tinyNextStep }
    }

    private var trimmed: String { step.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save(done: Bool) {
        task.tinyNextStep = trimmed
        task.stuckMarkedAt = task.stuckMarkedAt ?? Date()
        if moodBefore > 0 { task.tinyStepMoodBefore = moodBefore }
        if done {
            if moodAfter > 0 { task.tinyStepMoodAfter = moodAfter }
            task.tinyStepCompletedAt = Date()
        }
        task.touch()
        onComplete()
        dismiss()
    }
}

/// 1 to 5, tap again to clear. Neutral colors only.
struct MoodPicker: View {
    @Binding var value: Int

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            ForEach(1...5, id: \.self) { mood in
                Button {
                    value = (value == mood) ? 0 : mood
                } label: {
                    Text("\(mood)")
                        .font(DesignTokens.Typography.callout)
                        .frame(width: 34, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                                .fill(value == mood ? DesignTokens.Colors.accent.opacity(0.25) : DesignTokens.Colors.surface)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(format: Copy.a11yMoodOfFive, mood))
                .accessibilityAddTraits(value == mood ? AccessibilityTraits.isSelected : [])
            }
        }
    }
}
