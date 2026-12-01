import Foundation

// Parser service that manages parsing priority:
// 1. On-device Foundation Models (when available) - PRIMARY
// 2. Rule-based parser (always available) - FALLBACK
// 3. Remote API (optional, off by default) - USER OPT-IN ONLY

class ParserService: ObservableObject {
    @Published var currentParser: String = "Checking..."
    @Published var useRemoteAPI: Bool = false // OFF by default
    
    private var onDeviceParser: OnDeviceLLMParser
    private var ruleBasedParser: RuleBasedParser
    private var remoteParser: RemoteLLMParser
    
    init(folders: [Folder]) {
        self.onDeviceParser = OnDeviceLLMParser()
        self.ruleBasedParser = RuleBasedParser(folders: folders)
        self.remoteParser = RemoteLLMParser()
        
        updateCurrentParser()
    }
    
    func parse(_ input: String) async throws -> ParsedTaskData {
        // Priority 1: On-device AI (when available and supported)
        if onDeviceParser.isAvailable {
            do {
                let result = try await onDeviceParser.parse(input)
                await MainActor.run {
                    currentParser = onDeviceParser.parserName
                }
                return result
            } catch {
                // Fall through to rule-based if on-device fails
                print("On-device parsing failed, falling back to rule-based: \(error)")
            }
        }
        
        // Priority 2: Rule-based (always available)
        // This is the guaranteed fallback - no API key required
        let result = try await ruleBasedParser.parse(input)
        await MainActor.run {
            currentParser = ruleBasedParser.parserName
        }
        return result
        
        // Note: Remote API parser is NOT in the automatic chain.
        // It must be explicitly enabled by the user via useRemoteAPI toggle.
    }
    
    // Optional: Parse with remote API if user explicitly enabled it
    func parseWithRemoteAPI(_ input: String) async throws -> ParsedTaskData {
        guard useRemoteAPI else {
            throw ParserError.unavailable
        }
        
        guard remoteParser.isAvailable else {
            throw ParserError.unavailable
        }
        
        return try await remoteParser.parse(input)
    }
    
    private func updateCurrentParser() {
        if onDeviceParser.isAvailable {
            currentParser = onDeviceParser.parserName
        } else {
            currentParser = ruleBasedParser.parserName
        }
    }
    
    var availableParsers: [String] {
        var parsers = [ruleBasedParser.parserName] // Always available
        
        if onDeviceParser.isAvailable {
            parsers.insert(onDeviceParser.parserName, at: 0) // Preferred
        }
        
        if useRemoteAPI && remoteParser.isAvailable {
            parsers.append(remoteParser.parserName + " (Optional)")
        }
        
        return parsers
    }
}
