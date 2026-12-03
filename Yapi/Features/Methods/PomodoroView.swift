import SwiftUI
import SwiftData

/// Flexible pomodoro timer (10/15/25 min, hyperfocus-friendly)
struct PomodoroView: View {
    let task: TaskItem?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var selectedDuration = 1500  // 25 minutes
    @State private var isRunning = false
    @State private var timeLeft = 1500
    @State private var session: PomodoroSession?
    @State private var timer: Timer?
    
    var body: some View {
        VStack(spacing: 20) {
            Text(Copy.pomodoroTitle)
                .font(DesignTokens.Typography.title2)
            
            if !isRunning {
                Text(Copy.pomodoroChooseLength)
                    .font(DesignTokens.Typography.body)
                
                HStack(spacing: 12) {
                    ForEach([600, 900, 1500], id: \.self) { duration in
                        Button {
                            selectedDuration = duration
                            timeLeft = duration
                        } label: {
                            Text(durationLabel(duration))
                                .font(DesignTokens.Typography.callout)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(selectedDuration == duration ? DesignTokens.Colors.accent : DesignTokens.Colors.cardBackground)
                                .foregroundStyle(selectedDuration == duration ? .white : DesignTokens.Colors.textPrimary)
                                .cornerRadius(DesignTokens.Layout.cornerRadius)
                        }
                        .buttonStyle(.plain)
                    }
                }
                
                Text(Copy.pomodoroNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                
                Button(Copy.pomodoroStart) {
                    startTimer()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text(String(format: Copy.pomodoroRunning, timeLeft / 60, timeLeft % 60))
                    .font(.system(size: 48, weight: .light, design: .monospaced))
                
                if timeLeft == 0 {
                    Text(Copy.pomodoroTimeUp)
                        .font(DesignTokens.Typography.title3)
                        .foregroundStyle(DesignTokens.Colors.accent)
                    
                    HStack(spacing: 12) {
                        Button(Copy.pomodoroKeepGoing) {
                            keepGoing()
                        }
                        .buttonStyle(.borderedProminent)
                        
                        Button(Copy.pomodoroTakeBreak) {
                            endSession(keptGoing: false)
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    Button(Copy.focusEnd) {
                        endSession(keptGoing: false)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(24)
        .frame(width: 400)
    }
    
    private func durationLabel(_ seconds: Int) -> String {
        switch seconds {
        case 600: return Copy.pomodoro10
        case 900: return Copy.pomodoro15
        case 1500: return Copy.pomodoro25
        default: return "\(seconds / 60) min"
        }
    }
    
    private func startTimer() {
        let newSession = PomodoroSession(
            plannedDuration: selectedDuration,
            taskTitle: task?.title ?? ""
        )
        modelContext.insert(newSession)
        session = newSession
        
        isRunning = true
        timeLeft = selectedDuration
        
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if timeLeft > 0 {
                timeLeft -= 1
            } else {
                timer?.invalidate()
            }
        }
    }
    
    private func keepGoing() {
        timeLeft = 300  // Add 5 minutes
    }
    
    private func endSession(keptGoing: Bool) {
        timer?.invalidate()
        timer = nil
        
        if let session = session {
            session.end(keptGoing: keptGoing)
            try? modelContext.save()
        }
        
        dismiss()
    }
}
