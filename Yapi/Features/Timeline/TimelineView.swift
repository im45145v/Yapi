import SwiftUI
import SwiftData

// Feature 4: Gentle day timeline
// One vertical day, now line, past faded, no red grid
struct TimelineView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    
    @Query(filter: #Predicate<Task> { !$0.completed && !$0.isResting },
           sort: \Task.scheduledTime)
    private var tasks: [Task]
    
    @State private var currentTime = Date()
    @State private var showingReturnCard = false
    
    private let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.xl) {
                // Welcome back card (if returning after gap)
                if appState.showingReturnCard && !showingReturnCard {
                    ReturnCardView(onDismiss: {
                        showingReturnCard = true
                        appState.showingReturnCard = false
                    })
                    .transition(.scale.combined(with: .opacity))
                }
                
                // Timeline header
                HStack {
                    Text(Copy.timelineTitle)
                        .font(DesignTokens.Typography.title1)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    Spacer()
                    
                    Text(formattedDate(Date()))
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
                .padding(.horizontal, DesignTokens.Spacing.xl)
                
                // Timeline river
                ZStack(alignment: .topLeading) {
                    // Background river
                    Rectangle()
                        .fill(DesignTokens.Colors.surface)
                        .frame(width: 4)
                        .padding(.leading, 40)
                    
                    // Tasks
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                        ForEach(scheduledTasks) { task in
                            TimelineTaskRow(task: task, currentTime: currentTime)
                        }
                        
                        // Now line
                        NowLineView()
                            .padding(.vertical, DesignTokens.Spacing.md)
                        
                        // Upcoming tasks
                        ForEach(upcomingTasks) { task in
                            TimelineTaskRow(task: task, currentTime: currentTime)
                        }
                    }
                    .padding(.horizontal, DesignTokens.Spacing.xl)
                }
                
                // Unscheduled tasks (floating pebbles)
                if !unscheduledTasks.isEmpty {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        Text("Not scheduled")
                            .font(DesignTokens.Typography.caption)
                            .foregroundColor(DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, DesignTokens.Spacing.xl)
                        
                        FlowLayout(spacing: DesignTokens.Spacing.sm) {
                            ForEach(unscheduledTasks) { task in
                                TaskPebble(task: task)
                            }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.xl)
                    }
                }
            }
            .padding(.vertical, DesignTokens.Spacing.xl)
        }
        .onReceive(timer) { _ in
            currentTime = Date()
        }
        .onAppear {
            appState.markAppOpened()
        }
    }
    
    private var scheduledTasks: [Task] {
        tasks.filter { task in
            guard let scheduledTime = task.scheduledTime else { return false }
            return scheduledTime < currentTime
        }
    }
    
    private var upcomingTasks: [Task] {
        tasks.filter { task in
            guard let scheduledTime = task.scheduledTime else { return false }
            return scheduledTime >= currentTime
        }
    }
    
    private var unscheduledTasks: [Task] {
        tasks.filter { $0.scheduledTime == nil }
    }
    
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }
}

// Timeline task row
struct TimelineTaskRow: View {
    let task: Task
    let currentTime: Date
    @Environment(\.modelContext) private var modelContext
    
    var isPast: Bool {
        guard let scheduledTime = task.scheduledTime else { return false }
        return scheduledTime < currentTime
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            // Time indicator
            if let scheduledTime = task.scheduledTime {
                Text(timeString(scheduledTime))
                    .font(DesignTokens.Typography.caption)
                    .foregroundColor(isPast ? DesignTokens.Colors.pastFaded : DesignTokens.Colors.textSecondary)
                    .frame(width: 50, alignment: .trailing)
            }
            
            // Task card
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(isPast ? DesignTokens.Colors.pastFaded : DesignTokens.Colors.textPrimary)
                
                if let folder = task.inferredFolder {
                    Text(folder)
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(isPast ? DesignTokens.Colors.pastFaded : DesignTokens.Colors.accent)
                }
                
                // Complete button
                if !isPast {
                    Button(Copy.taskComplete) {
                        task.complete()
                        try? modelContext.save()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.caption)
                    .foregroundColor(DesignTokens.Colors.success)
                }
            }
            .padding(DesignTokens.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isPast ? DesignTokens.Colors.surface.opacity(0.5) : DesignTokens.Colors.surface)
            .cornerRadius(DesignTokens.CornerRadius.md)
            .opacity(isPast ? 0.6 : 1.0)
        }
    }
    
    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

// Now line
struct NowLineView: View {
    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Circle()
                .fill(DesignTokens.Colors.accent)
                .frame(width: 8, height: 8)
                .padding(.leading, 38)
            
            Text(Copy.timelineNowLine)
                .font(DesignTokens.Typography.captionBold)
                .foregroundColor(DesignTokens.Colors.accent)
            
            Rectangle()
                .fill(DesignTokens.Colors.accent)
                .frame(height: 2)
        }
    }
}

// Unscheduled task pebble
struct TaskPebble: View {
    let task: Task
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text(task.title)
                .font(DesignTokens.Typography.caption)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            Button(action: {
                task.complete()
                try? modelContext.save()
            }) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.CornerRadius.lg)
    }
}
