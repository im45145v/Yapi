import Foundation
import SwiftData

/// One stretch of time with one app in front. Local only, opt-in only.
/// Stores the app name and bundle id. Never window titles, URLs, keystrokes or screenshots.
@Model
final class UsageSample {
    var id: UUID = UUID()
    /// When the stretch started.
    var timestamp: Date = Date()
    var appName: String = ""
    var bundleIdentifier: String = ""
    var durationSeconds: TimeInterval = 0

    init(appName: String, bundleIdentifier: String, startedAt: Date, durationSeconds: TimeInterval) {
        self.id = UUID()
        self.timestamp = startedAt
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.durationSeconds = durationSeconds
    }
}
