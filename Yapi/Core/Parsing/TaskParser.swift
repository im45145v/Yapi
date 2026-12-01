import Foundation

// Parsing result with inferred metadata
struct ParsedTaskData {
    let title: String
    let notes: String
    let scheduledDate: Date?
    let scheduledTime: Date?
    let duration: TimeInterval // seconds
    let inferredFolder: String?
    let confidence: Double // 0.0 to 1.0
    let people: [String] // Extracted person names
}

// Parser protocol - allows multiple parsing strategies
protocol TaskParser {
    func parse(_ input: String) async throws -> ParsedTaskData
    var isAvailable: Bool { get }
    var parserName: String { get }
}

enum ParserError: Error {
    case unavailable
    case parsingFailed(String)
}
