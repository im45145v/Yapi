import Foundation
import SwiftData

/// A dumb, timestamped dump. No scores, no streaks, no word counts.
@Model
final class JournalEntry {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var text: String = "" // Transcript or typed text
    /// File name inside Application Support/Yapi/Journal (never an absolute path,
    /// so entries survive the app container moving).
    var audioFileName: String?
    var duration: TimeInterval = 0 // Audio length in seconds
    var transcribedOnDevice: Bool = false

    init(text: String, audioFileName: String? = nil, duration: TimeInterval = 0, transcribedOnDevice: Bool = false) {
        self.id = UUID()
        self.timestamp = Date()
        self.text = text
        self.audioFileName = audioFileName
        self.duration = duration
        self.transcribedOnDevice = transcribedOnDevice
    }

    var audioURL: URL? {
        guard let audioFileName else { return nil }
        let url = JournalStorage.directory.appendingPathComponent(audioFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

enum JournalStorage {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Yapi/Journal", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func newRecordingURL() -> URL {
        let stamp = Int(Date().timeIntervalSince1970)
        return directory.appendingPathComponent("journal-\(stamp)-\(UUID().uuidString.prefix(6)).m4a")
    }

    static func deleteAudio(named name: String?) {
        guard let name else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    static func deleteAllAudio() {
        try? FileManager.default.removeItem(at: directory)
    }
}
