import SwiftUI

// Feature 6: Companion pet (light build)
// Simple states: idle, curious, working, happy, napping
// NO decay, NO punishment, NO death

enum PetMood {
    case idle
    case curious
    case working
    case happy
    case napping
    
    var emoji: String {
        switch self {
        case .idle: return "🐱"
        case .curious: return "🐱❓"
        case .working: return "🐱💻"
        case .happy: return "🐱✨"
        case .napping: return "😴🐱"
        }
    }
    
    var message: String {
        switch self {
        case .idle: return "Here with you"
        case .curious: return Copy.petCurious
        case .working: return "Working together"
        case .happy: return Copy.petCheering
        case .napping: return Copy.petNapping
        }
    }
}

struct CompanionPetView: View {
    let mood: PetMood
    @State private var isAnimating = false
    
    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            // Pet visual (placeholder - can be replaced with sprite/animation)
            Text(mood.emoji)
                .font(.system(size: 60))
                .scaleEffect(isAnimating ? 1.1 : 1.0)
                .animation(DesignTokens.Animation.spring(), value: isAnimating)
            
            Text(mood.message)
                .font(DesignTokens.Typography.caption)
                .foregroundColor(DesignTokens.Colors.textSecondary)
        }
        .onAppear {
            // Gentle bounce animation
            withAnimation(DesignTokens.Animation.spring()) {
                isAnimating = true
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(DesignTokens.Animation.spring()) {
                    isAnimating = false
                }
            }
        }
    }
}

// Pet logic service
class CompanionService: ObservableObject {
    @Published var currentMood: PetMood = .idle
    
    // React to completed hard tasks
    func reactToTaskCompletion(_ task: Task) {
        if task.markedAsHard || task.returnCount > 2 {
            currentMood = .happy
            
            // Return to idle after celebration
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self.currentMood = .idle
            }
        }
    }
    
    // React to focus session
    func reactToFocusStart() {
        currentMood = .working
    }
    
    func reactToFocusEnd() {
        currentMood = .happy
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            self.currentMood = .idle
        }
    }
    
    // React to return after absence
    func reactToReturn() {
        currentMood = .happy
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            self.currentMood = .idle
        }
    }
}
