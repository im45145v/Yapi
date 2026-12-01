import Foundation
import NaturalLanguage

class RuleBasedParser: TaskParser {
    var isAvailable: Bool { true }
    var parserName: String { "Rule-Based" }
    
    private let folders: [Folder]
    
    init(folders: [Folder]) {
        self.folders = folders
    }
    
    func parse(_ input: String) async throws -> ParsedTaskData {
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Extract dates using NSDataDetector
        let (scheduledDate, scheduledTime, duration) = extractDateAndTime(from: input)
        
        // Classify into folder based on keywords
        let inferredFolder = classifyFolder(from: input)
        
        // Extract person names using NLTagger
        let people = extractPersonNames(from: input)
        
        return ParsedTaskData(
            title: title,
            notes: "",
            scheduledDate: scheduledDate,
            scheduledTime: scheduledTime,
            duration: duration,
            inferredFolder: inferredFolder,
            confidence: inferredFolder != nil ? 0.75 : 0.5,
            people: people
        )
    }
    
    // MARK: - Date & Time Extraction
    
    private func extractDateAndTime(from text: String) -> (Date?, Date?, TimeInterval) {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        let matches = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text))
        
        var extractedDate: Date?
        var extractedTime: Date?
        var duration: TimeInterval = 1800 // Default 30 minutes
        
        if let match = matches?.first, let date = match.date {
            extractedDate = date
            extractedTime = date
            
            // If duration is mentioned, extract it
            if let durationMatch = match.duration {
                duration = durationMatch
            }
            
            // Add buffer (10% of duration, minimum 5 minutes)
            let buffer = max(duration * 0.1, 300)
            duration += buffer
        }
        
        return (extractedDate, extractedTime, duration)
    }
    
    // MARK: - Folder Classification
    
    private func classifyFolder(from text: String) -> String? {
        let lowercased = text.lowercased()
        
        // Check each folder's keywords
        for folder in folders {
            for keyword in folder.keywords {
                if lowercased.contains(keyword.lowercased()) {
                    return folder.name
                }
            }
        }
        
        // Default to Inbox if uncertain
        return "Inbox"
    }
    
    // MARK: - Person Name Extraction
    
    private func extractPersonNames(from text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        
        var names: [String] = []
        
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType) { tag, range in
            if tag == .personalName {
                let name = String(text[range])
                names.append(name)
            }
            return true
        }
        
        return names
    }
}
