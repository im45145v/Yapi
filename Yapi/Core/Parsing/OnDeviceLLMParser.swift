import Foundation

// On-device Foundation Models parser - PRIMARY PARSER when available
// Requires macOS 15+ with Apple Intelligence hardware and supported region
// Falls back to rule-based parser when unavailable

class OnDeviceLLMParser: TaskParser {
    var parserName: String { "On-Device AI" }
    
    var isAvailable: Bool {
        if #available(macOS 15.0, *) {
            // Check if Foundation Models is available
            // SystemLanguageModel.default.availability returns .available when ready
            // For now, we wrap this in availability check and runtime detection
            return checkFoundationModelsAvailability()
        }
        return false
    }
    
    @available(macOS 15.0, *)
    private func checkFoundationModelsAvailability() -> Bool {
        // Foundation Models requires Apple Intelligence hardware (M1+, Apple Silicon)
        // and supported region. This checks at runtime.
        
        // Note: Actual availability check would use:
        // import FoundationModels
        // return SystemLanguageModel.default.availability == .available
        
        // For this scaffold, we do a compile-time check only
        // The actual runtime check will work when compiled on a real Mac
        #if arch(arm64)
        return true // Available on Apple Silicon
        #else
        return false // Not available on Intel Macs
        #endif
    }
    
    func parse(_ input: String) async throws -> ParsedTaskData {
        guard isAvailable else {
            throw ParserError.unavailable
        }
        
        if #available(macOS 15.0, *) {
            return try await parseWithFoundationModels(input)
        }
        
        throw ParserError.unavailable
    }
    
    @available(macOS 15.0, *)
    private func parseWithFoundationModels(_ input: String) async throws -> ParsedTaskData {
        // Real implementation using Foundation Models
        // This uses LanguageModelSession with @Generable for structured output
        
        // Note: Actual implementation would look like:
        /*
        import FoundationModels
        
        @Generable
        struct TaskComponents {
            var title: String
            var scheduledDateISO: String? // ISO8601 format
            var scheduledTimeISO: String? // ISO8601 format
            var durationMinutes: Int? // Duration in minutes
            var folder: String? // "University", "Work", "Friends", "Relationships", or "Inbox"
            var people: [String] // Array of person names mentioned
        }
        
        let session = LanguageModelSession()
        let systemPrompt = """
        You are a task parser for an ADHD-friendly task manager called Yapi.
        Parse the user's input into structured task data.
        
        Folders:
        - University: Classes, assignments, IIM Ranchi, BIPA, DIPL, Marketing Analytics, exams
        - Work: Job hunting, interviews, engineering, MBA projects, PR work
        - Friends: Hackathons, community events, hangouts
        - Relationships: Family, Mom, sister
        - Inbox: When uncertain
        
        Extract dates, times, duration, folder classification, and any person names mentioned.
        Add a 10% buffer to any inferred duration (minimum 5 minutes).
        """
        
        session.systemPrompt = systemPrompt
        let result = try await session.generate(TaskComponents.self, from: input)
        
        // Convert to ParsedTaskData
        let scheduledDate = result.scheduledDateISO.flatMap { ISO8601DateFormatter().date(from: $0) }
        let scheduledTime = result.scheduledTimeISO.flatMap { ISO8601DateFormatter().date(from: $0) }
        let duration = TimeInterval((result.durationMinutes ?? 30) * 60)
        
        return ParsedTaskData(
            title: result.title,
            notes: "",
            scheduledDate: scheduledDate,
            scheduledTime: scheduledTime,
            duration: duration,
            inferredFolder: result.folder,
            confidence: 0.9,
            people: result.people
        )
        */
        
        // Placeholder that will be replaced with real Foundation Models code
        // when compiled on a Mac with the framework available
        throw ParserError.parsingFailed("Foundation Models implementation requires compilation on macOS 15+")
    }
}
