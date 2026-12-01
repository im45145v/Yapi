import SwiftUI
import SwiftData

// Feature 7: Body-doubling focus session (light build)
// Visual timer, pet companion, gentle end summary
struct FocusView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    
    let task: Task?
    
    @State private var intent = ""
    @State private var selectedDuration: TimeInterval = 1500 // 25 min default
    @State private var currentSession: FocusSession?
    @State private var elapsedTime: TimeInterval = 0
    @State private var showingSummary = false
    
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(spacing: DesignTokens.Spacing.xl) {
            if let session = currentSession, !showingSummary {
                // Active session
                activeSessionView(session: session)
            } else if showingSummary, let session = currentSession {
                // Summary
                sessionSummaryView(session: session)
            } else {
                // Start screen
                startSessionView
            }
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: 500)
        .onReceive(timer) { _ in
            if currentSession != nil {
                elapsedTime += 1
            }
        }
    }
    
    // MARK: - Start Session
    
    private var startSessionView: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            // Pet companion
            CompanionPetView(mood: .curious)
                .frame(height: 100)
            
            Text(Copy.focusStart)
                .font(DesignTokens.Typography.title2)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            if let task = task {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.surface)
                    .cornerRadius(DesignTokens.CornerRadius.md)
            }
            
            // Intent field
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text(Copy.focusIntent)
                    .font(DesignTokens.Typography.caption)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                
                TextField("Just open the doc...", text: $intent)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.Typography.body)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.surface)
                    .cornerRadius(DesignTokens.CornerRadius.md)
            }
            
            // Duration picker
            Picker("Duration", selection: $selectedDuration) {
                Text("10 min").tag(TimeInterval(600))
                Text("25 min").tag(TimeInterval(1500))
                Text("45 min").tag(TimeInterval(2700))
                Text("60 min").tag(TimeInterval(3600))
            }
            .pickerStyle(.segmented)
            
            // Start button
            Button(action: startSession) {
                Text("Start")
                    .font(DesignTokens.Typography.bodyBold)
                    .frame(maxWidth: .infinity)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.accent)
                    .foregroundColor(.white)
                    .cornerRadius(DesignTokens.CornerRadius.md)
            }
            .buttonStyle(.plain)
            .disabled(intent.isEmpty)
        }
    }
    
    // MARK: - Active Session
    
    private func activeSessionView(session: FocusSession) -> some View {
        VStack(spacing: DesignTokens.Spacing.xl) {
            // Pet companion (working with you)
            CompanionPetView(mood: .working)
                .frame(height: 100)
            
            Text(Copy.focusInProgress)
                .font(DesignTokens.Typography.title2)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            Text(session.intent)
                .font(DesignTokens.Typography.body)
                .foregroundColor(DesignTokens.Colors.textSecondary)
            
            // Visual timer (draining circle)
            ZStack {
                Circle()
                    .stroke(DesignTokens.Colors.surface, lineWidth: 20)
                    .frame(width: 200, height: 200)
                
                Circle()
                    .trim(from: 0, to: progressFraction)
                    .stroke(DesignTokens.Colors.accent, style: StrokeStyle(lineWidth: 20, lineCap: .round))
                    .frame(width: 200, height: 200)
                    .rotationEffect(.degrees(-90))
                    .animation(DesignTokens.Animation.easeOut(), value: progressFraction)
                
                VStack {
                    Text(timeRemaining)
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    Text("remaining")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
            }
            
            // End session button
            Button(action: endSession) {
                Text(Copy.focusEnd)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
            .buttonStyle(.plain)
            
            Text(Copy.focusEndEarly)
                .font(DesignTokens.Typography.caption)
                .foregroundColor(DesignTokens.Colors.textTertiary)
        }
    }
    
    // MARK: - Summary
    
    private func sessionSummaryView(session: FocusSession) -> some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            // Pet cheering
            CompanionPetView(mood: .happy)
                .frame(height: 100)
            
            Text(String(format: Copy.focusSummary, session.actualDurationFormatted))
                .font(DesignTokens.Typography.title2)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            Text(Copy.focusSummaryNoJudgment)
                .font(DesignTokens.Typography.body)
                .foregroundColor(DesignTokens.Colors.textSecondary)
            
            Button("Done") {
                showingSummary = false
                currentSession = nil
                elapsedTime = 0
            }
            .buttonStyle(.plain)
            .font(DesignTokens.Typography.bodyBold)
            .foregroundColor(DesignTokens.Colors.accent)
        }
    }
    
    // MARK: - Logic
    
    private func startSession() {
        let session = FocusSession(task: task, intent: intent, plannedDuration: selectedDuration)
        modelContext.insert(session)
        try? modelContext.save()
        
        currentSession = session
        appState.activeFocusSession = session
        elapsedTime = 0
    }
    
    private func endSession() {
        guard let session = currentSession else { return }
        
        session.end(early: elapsedTime < session.plannedDuration - 60)
        try? modelContext.save()
        
        appState.activeFocusSession = nil
        showingSummary = true
        
        // Increment return count if associated with task
        task?.incrementReturn()
        try? modelContext.save()
    }
    
    private var progressFraction: CGFloat {
        guard let session = currentSession else { return 1.0 }
        let fraction = elapsedTime / session.plannedDuration
        return CGFloat(1.0 - min(fraction, 1.0))
    }
    
    private var timeRemaining: String {
        guard let session = currentSession else { return "0:00" }
        let remaining = max(0, session.plannedDuration - elapsedTime)
        let minutes = Int(remaining / 60)
        let seconds = Int(remaining.truncatingRemainder(dividingBy: 60))
        return String(format: "%d:%02d", minutes, seconds)
    }
}
