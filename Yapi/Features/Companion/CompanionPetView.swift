import SwiftUI

// Optional companion pet. Simple moods only.
// NEVER decays, never gets sad, never leaves, never punishes.

enum PetMood: String {
    case idle, curious, working, happy, napping

    var emoji: String {
        switch self {
        case .idle: return "🐱"
        case .curious: return "🐈"
        case .working: return "🐈‍⬛"
        case .happy: return "😸"
        case .napping: return "😴"
        }
    }

    var message: String {
        switch self {
        case .idle: return Copy.petIdle
        case .curious: return Copy.petCurious
        case .working: return Copy.petWorking
        case .happy: return Copy.petCheering
        case .napping: return Copy.petNapping
        }
    }
}

struct CompanionPetView: View {
    let mood: PetMood
    var showsMessage = true
    @State private var bob = false

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            Text(mood.emoji)
                .font(.system(size: 54))
                .offset(y: bob ? -3 : 3)
                .animation(
                    DesignTokens.Animation.reduceMotion ? nil : .easeInOut(duration: 1.8).repeatForever(autoreverses: true),
                    value: bob
                )
                .accessibilityHidden(true)
            if showsMessage {
                Text(mood.message)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
        .onAppear { bob = true }
    }
}

/// App-wide pet state. Celebrates effort, then goes back to calm.
final class CompanionService: ObservableObject {
    static let shared = CompanionService()
    static let enabledKey = "yapi.pet.enabled"

    @Published private(set) var currentMood: PetMood = .idle
    private var resetWork: DispatchWorkItem?

    func reactToTaskCompletion(_ task: TaskItem) {
        // Hard things and things you kept coming back to get the big reaction.
        if task.markedAsHard || task.returnCount >= 2 {
            show(.happy, for: 4)
        } else {
            show(.happy, for: 1.5)
        }
    }

    /// A habit check-in: a small smile. Missed days never change the pet.
    func reactToHabit() { show(.happy, for: 1.5) }
    func reactToFocusStart() { show(.working, for: nil) }
    func reactToFocusEnd() { show(.happy, for: 4) }
    func reactToReturn() { show(.happy, for: 3) }
    func rest() { show(.napping, for: nil) }

    private func show(_ mood: PetMood, for seconds: TimeInterval?) {
        resetWork?.cancel()
        currentMood = mood
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.currentMood = .idle }
        resetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
