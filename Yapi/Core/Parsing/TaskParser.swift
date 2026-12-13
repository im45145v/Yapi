import Foundation

/// Where a parse came from. Shown quietly in the capture panel, never as an error.
enum ParseSource: String {
    case onDevice = "on-device"
    case rules = "rules"
    case remote = "remote"
    case user = "you"
}

/// Parsing result with inferred metadata. Every field is optional in spirit:
/// capture never requires any of it.
struct ParsedTaskData: Equatable {
    var title: String
    var notes: String = ""
    /// Start of the day the task belongs to, when a day was mentioned.
    var scheduledDate: Date?
    /// Exact start time, only when a clock time / part of day was mentioned.
    var scheduledTime: Date?
    /// Seconds, buffer included.
    var duration: TimeInterval = 1800
    /// True when the user actually said how long ("for 2 hours").
    var durationWasStated: Bool = false
    var inferredFolder: String?
    var confidence: Double = 0.5 // 0.0 to 1.0
    var people: [String] = []
    var source: ParseSource = .rules
}

/// Parser protocol, so strategies can be swapped.
protocol TaskParser {
    func parse(_ input: String) async throws -> ParsedTaskData
    var isAvailable: Bool { get }
    var parserName: String { get }
}

enum ParserError: Error {
    case unavailable
    case timedOut
    case parsingFailed(String)
}
