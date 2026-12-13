import SwiftUI

/// Implementation intention ("When X, I'll Y") for one task.
struct ImplementationIntentionSheet: View {
    let task: TaskItem
    @Environment(\.dismiss) private var dismiss
    @State private var cue = ""
    @State private var action = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(Copy.implementationIntentionTitle)
                .font(DesignTokens.Typography.title3)
            Text(task.title)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(1)

            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.implementationIntentionWhen)
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.implementationIntentionWhenPlaceholder, text: $cue)
                    .textFieldStyle(.roundedBorder)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.implementationIntentionThen)
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.implementationIntentionThenPlaceholder, text: $action)
                    .textFieldStyle(.roundedBorder)
            }

            let preview = MethodsLogic.intentionText(when: cue, then: action)
            if !preview.isEmpty {
                Text(preview)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(Copy.implementationIntentionHelp)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if !task.implementationIntention.isEmpty {
                    Button(Copy.implementationIntentionClear) {
                        task.implementationIntention = ""
                        task.touch()
                        dismiss()
                    }
                    .buttonStyle(SoftButtonStyle())
                }
                Spacer()
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(Copy.save) {
                    task.implementationIntention = preview
                    task.touch()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(preview.isEmpty)
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 420)
        .onAppear {
            let parts = MethodsLogic.intentionParts(task.implementationIntention)
            cue = parts.cue
            action = parts.action
        }
    }
}
