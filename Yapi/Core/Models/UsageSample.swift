import Foundation
import SwiftData

@Model
final class UsageSample {
    var id: UUID
    var timestamp: Date
    var appName: String
    var bundleIdentifier: String
    var durationSeconds: TimeInterval
    
    init(appName: String, bundleIdentifier: String, durationSeconds: TimeInterval) {
        self.id = UUID()
        self.timestamp = Date()
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.durationSeconds = durationSeconds
    }
}
