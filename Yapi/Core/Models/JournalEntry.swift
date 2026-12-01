import Foundation
import SwiftData

@Model
final class JournalEntry {
    var id: UUID
    var timestamp: Date
    var text: String // Transcribed text or typed text
    var audioFileURL: String? // Local file path if audio was recorded
    var duration: TimeInterval // Audio duration in seconds
    
    init(text: String, audioFileURL: String? = nil, duration: TimeInterval = 0) {
        self.id = UUID()
        self.timestamp = Date()
        self.text = text
        self.audioFileURL = audioFileURL
        self.duration = duration
    }
}
