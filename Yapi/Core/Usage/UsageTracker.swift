import Foundation
import AppKit
import SwiftData

// Local-only usage tracker (OPT-IN)
// Tracks frontmost app only - no Accessibility permission needed
// NO scores, NO shame, NO "wasted time" labels
// Curious observations only: "Afternoons tend to be your deep-work window"

class UsageTracker: ObservableObject {
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "yapi.usageTracking.enabled")
            if isEnabled {
                startTracking()
            } else {
                stopTracking()
            }
        }
    }
    
    private var currentApp: (name: String, bundleID: String)?
    private var appStartTime: Date?
    private var container: ModelContainer?
    
    private let enabledKey = "yapi.usageTracking.enabled"
    
    init() {
        self.isEnabled = UserDefaults.standard.bool(forKey: enabledKey)
    }
    
    func configure(container: ModelContainer) {
        self.container = container
        
        if isEnabled {
            startTracking()
        }
    }
    
    private func startTracking() {
        // Listen for app activation changes
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        
        // Record initial app
        recordCurrentApp()
    }
    
    private func stopTracking() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        
        // Save any pending session
        if let currentApp = currentApp, let startTime = appStartTime {
            saveSample(appName: currentApp.name, bundleID: currentApp.bundleID, startTime: startTime)
        }
        
        currentApp = nil
        appStartTime = nil
    }
    
    @objc private func appDidActivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        
        // Save previous app session
        if let currentApp = currentApp, let startTime = appStartTime {
            saveSample(appName: currentApp.name, bundleID: currentApp.bundleID, startTime: startTime)
        }
        
        // Start tracking new app
        currentApp = (name: app.localizedName ?? "Unknown", bundleID: app.bundleIdentifier ?? "unknown")
        appStartTime = Date()
    }
    
    private func recordCurrentApp() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        
        currentApp = (name: app.localizedName ?? "Unknown", bundleID: app.bundleIdentifier ?? "unknown")
        appStartTime = Date()
    }
    
    private func saveSample(appName: String, bundleID: String, startTime: Date) {
        guard let container = container else { return }
        
        let duration = Date().timeIntervalSince(startTime)
        
        // Only save sessions longer than 5 seconds (filter out quick switches)
        guard duration >= 5 else { return }
        
        let context = ModelContext(container)
        let sample = UsageSample(appName: appName, bundleIdentifier: bundleID, durationSeconds: duration)
        context.insert(sample)
        
        try? context.save()
    }
    
    // MARK: - Insights (non-judgmental observations)
    
    func getInsights(from context: ModelContext, days: Int = 7) throws -> [UsageInsight] {
        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        
        let descriptor = FetchDescriptor<UsageSample>(
            predicate: #Predicate { $0.timestamp >= startDate }
        )
        
        let samples = try context.fetch(descriptor)
        
        var insights: [UsageInsight] = []
        
        // Group by hour of day
        let hourPattern = analyzeByHourOfDay(samples: samples)
        if let deepWorkHour = hourPattern.maxElement(by: { $0.value < $1.value })?.key {
            let period = hourPeriodName(hour: deepWorkHour)
            insights.append(UsageInsight(
                type: .pattern,
                title: "Deep work window",
                observation: "\(period) tends to be your focused time"
            ))
        }
        
        // Top apps (neutral framing)
        let topApps = topAppsByTime(samples: samples, limit: 3)
        for (index, app) in topApps.enumerated() {
            insights.append(UsageInsight(
                type: .topApp,
                title: app.name,
                observation: "\(formatDuration(app.duration)) this week"
            ))
        }
        
        return insights
    }
    
    private func analyzeByHourOfDay(samples: [UsageSample]) -> [Int: TimeInterval] {
        var hourTotals: [Int: TimeInterval] = [:]
        
        for sample in samples {
            let hour = Calendar.current.component(.hour, from: sample.timestamp)
            hourTotals[hour, default: 0] += sample.durationSeconds
        }
        
        return hourTotals
    }
    
    private func topAppsByTime(samples: [UsageSample], limit: Int) -> [(name: String, duration: TimeInterval)] {
        var appTotals: [String: TimeInterval] = [:]
        
        for sample in samples {
            appTotals[sample.appName, default: 0] += sample.durationSeconds
        }
        
        return appTotals
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .map { (name: $0.key, duration: $0.value) }
    }
    
    private func hourPeriodName(hour: Int) -> String {
        switch hour {
        case 0..<6: return "Early morning"
        case 6..<12: return "Morning"
        case 12..<17: return "Afternoon"
        case 17..<21: return "Evening"
        default: return "Night"
        }
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds / 3600)
        let minutes = Int((seconds.truncatingRemainder(dividingBy: 3600)) / 60)
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// Non-judgmental insight model
struct UsageInsight: Identifiable {
    let id = UUID()
    let type: InsightType
    let title: String
    let observation: String
    
    enum InsightType {
        case pattern
        case topApp
        case recovery // "Came back to task 4 times"
    }
}
