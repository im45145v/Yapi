import Foundation
import AppKit
import CoreGraphics
import SwiftData

/// Local-only, opt-in usage tracker.
///
/// What it stores: frontmost app name, bundle id, start time, length.
/// What it never stores: window titles, URLs, documents, keystrokes, screenshots.
/// No Accessibility or Screen Recording permission is needed. Nothing leaves this Mac.
final class UsageTracker: ObservableObject {
    static let shared = UsageTracker()

    private enum Keys {
        static let enabled = "yapi.usageTracking.enabled"
        static let excluded = "yapi.usageTracking.excludedBundleIDs"
        static let pausedUntil = "yapi.usageTracking.pausedUntil"
    }

    /// Off until the person turns it on.
    @Published var isEnabled: Bool {
        didSet {
            guard oldValue != isEnabled else { return }
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
            if isEnabled { startTracking() } else { stopTracking() }
        }
    }
    @Published private(set) var excludedBundleIDs: Set<String>
    @Published private(set) var pausedUntil: Date?
    /// Bumps whenever new data is saved, so views can refresh.
    @Published private(set) var revision = 0

    /// Samples older than this are pruned automatically.
    let retentionDays = 30
    /// Long stretches are saved in slices so hour-of-day buckets stay accurate.
    private let sliceLength: TimeInterval = 5 * 60
    /// No keyboard/mouse input for this long = away, not "using" the app.
    private let idleThreshold: TimeInterval = 5 * 60

    private var currentApp: (name: String, bundleID: String)?
    private var segmentStart: Date?
    private var container: ModelContainer?
    private var observers: [NSObjectProtocol] = []
    private var tick: Timer?

    private init() {
        let defaults = UserDefaults.standard
        self.isEnabled = defaults.bool(forKey: Keys.enabled)
        var excluded = Set(defaults.stringArray(forKey: Keys.excluded) ?? [])
        if let own = Bundle.main.bundleIdentifier { excluded.insert(own) }
        excluded.insert("com.apple.loginwindow")
        excluded.insert("com.apple.ScreenSaver.Engine")
        self.excludedBundleIDs = excluded
        if let paused = defaults.object(forKey: Keys.pausedUntil) as? Date, paused > Date() {
            self.pausedUntil = paused
        }
    }

    func configure(container: ModelContainer) {
        self.container = container
        prune()
        if isEnabled { startTracking() }
    }

    // MARK: - Controls

    var isPaused: Bool {
        if let pausedUntil, pausedUntil > Date() { return true }
        return false
    }

    func pause(for interval: TimeInterval = 3600) {
        flushSegment(endingAt: Date())
        let until = Date().addingTimeInterval(interval)
        pausedUntil = until
        UserDefaults.standard.set(until, forKey: Keys.pausedUntil)
        currentApp = nil
    }

    func resume() {
        pausedUntil = nil
        UserDefaults.standard.removeObject(forKey: Keys.pausedUntil)
        recordFrontmostApp()
    }

    func exclude(bundleID: String) {
        excludedBundleIDs.insert(bundleID)
        persistExclusions()
        if currentApp?.bundleID == bundleID {
            currentApp = nil
            segmentStart = nil
        }
        deleteSamples(bundleID: bundleID)
    }

    func include(bundleID: String) {
        excludedBundleIDs.remove(bundleID)
        persistExclusions()
    }

    /// Removes every usage sample. Keeps the on/off choice.
    func deleteAllData() {
        currentApp = nil
        segmentStart = nil
        guard let container else { return }
        let context = ModelContext(container)
        try? context.delete(model: UsageSample.self)
        try? context.save()
        bump()
        if isEnabled { recordFrontmostApp() }
    }

    /// Saves the in-progress stretch (app quitting).
    func flush() {
        flushSegment(endingAt: Date())
    }

    // MARK: - Tracking

    private func startTracking() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.switchTo(app)
        })
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.flushSegment(endingAt: Date())
                self?.segmentStart = nil
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.recordFrontmostApp()
            })
        }
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.onTick() }
        RunLoop.main.add(timer, forMode: .common)
        tick = timer
        recordFrontmostApp()
    }

    private func stopTracking() {
        flushSegment(endingAt: Date())
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
        tick?.invalidate()
        tick = nil
        currentApp = nil
        segmentStart = nil
    }

    private func onTick() {
        if let pausedUntil, pausedUntil <= Date() {
            resume()
        }
        guard !isPaused else { return }

        let idle = Self.secondsSinceLastInput()
        if idle >= idleThreshold {
            // Close the stretch at the moment input stopped.
            if segmentStart != nil {
                flushSegment(endingAt: Date().addingTimeInterval(-idle))
                segmentStart = nil
            }
            return
        }
        if segmentStart == nil {
            recordFrontmostApp()
            return
        }
        if let start = segmentStart, Date().timeIntervalSince(start) >= sliceLength {
            let now = Date()
            flushSegment(endingAt: now)
            segmentStart = now
        }
    }

    private func switchTo(_ app: NSRunningApplication) {
        let now = Date()
        flushSegment(endingAt: now)
        guard !isPaused else { return }
        let bundleID = app.bundleIdentifier ?? "unknown"
        guard !excludedBundleIDs.contains(bundleID) else {
            currentApp = nil
            segmentStart = nil
            return
        }
        currentApp = (app.localizedName ?? bundleID, bundleID)
        segmentStart = now
    }

    private func recordFrontmostApp() {
        guard isEnabled, !isPaused, let app = NSWorkspace.shared.frontmostApplication else { return }
        let bundleID = app.bundleIdentifier ?? "unknown"
        guard !excludedBundleIDs.contains(bundleID) else { return }
        currentApp = (app.localizedName ?? bundleID, bundleID)
        segmentStart = Date()
    }

    private func flushSegment(endingAt end: Date) {
        guard let app = currentApp, let start = segmentStart, let container else { return }
        let duration = end.timeIntervalSince(start)
        segmentStart = end
        guard duration >= 5 else { return } // ignore quick flicks between apps
        let context = ModelContext(container)
        context.insert(UsageSample(appName: app.name, bundleIdentifier: app.bundleID, startedAt: start, durationSeconds: duration))
        try? context.save()
        bump()
    }

    private func prune() {
        guard let container else { return }
        let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: Date()) ?? Date()
        let context = ModelContext(container)
        try? context.delete(model: UsageSample.self, where: #Predicate { $0.timestamp < cutoff })
        try? context.save()
    }

    private func deleteSamples(bundleID: String) {
        guard let container else { return }
        let context = ModelContext(container)
        try? context.delete(model: UsageSample.self, where: #Predicate { $0.bundleIdentifier == bundleID })
        try? context.save()
        bump()
    }

    private func persistExclusions() {
        UserDefaults.standard.set(Array(excludedBundleIDs).sorted(), forKey: Keys.excluded)
    }

    private func bump() {
        DispatchQueue.main.async { self.revision += 1 }
    }

    /// Seconds since any keyboard/mouse input. Works in the sandbox, no permission needed.
    static func secondsSinceLastInput() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    // MARK: - Reading

    func segments(in context: ModelContext, days: Int) -> [UsageSegment] {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let descriptor = FetchDescriptor<UsageSample>(
            predicate: #Predicate { $0.timestamp >= start },
            sortBy: [SortDescriptor(\UsageSample.timestamp)]
        )
        let samples = (try? context.fetch(descriptor)) ?? []
        return samples.map { UsageSegment(start: $0.timestamp, duration: $0.durationSeconds, appName: $0.appName, bundleID: $0.bundleIdentifier) }
    }
}
