import Foundation
import Security

// STUB: Remote API parser (OpenAI, Anthropic, etc.)
// API key stored in Keychain, never in source code
// This is a stub - the actual API call is not implemented

class RemoteLLMParser: TaskParser {
    var parserName: String { "Remote AI" }
    
    private let keychainService = "com.yapi.apikey"
    private let keychainAccount = "remote-llm"
    
    var isAvailable: Bool {
        // Check if API key is configured
        return getAPIKey() != nil
    }
    
    func parse(_ input: String) async throws -> ParsedTaskData {
        guard let apiKey = getAPIKey() else {
            throw ParserError.unavailable
        }
        
        // STUB: Would make API request here
        // Example: POST to OpenAI/Anthropic with structured output
        
        // For now, throw unavailable
        throw ParserError.unavailable
        
        // Example implementation (commented out):
        /*
        let url = URL(string: "https://api.openai.com/v1/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let prompt = """
        Parse this task into structured data. Only send the captured text, never usage or journal data.
        Input: \(input)
        Output JSON: { "title": string, "scheduledDate": ISO8601?, "folder": string?, "people": [string] }
        """
        
        // ... make request, parse response
        */
    }
    
    // MARK: - Keychain Management
    
    func saveAPIKey(_ key: String) -> Bool {
        let data = key.data(using: .utf8)!
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data
        ]
        
        // Delete any existing item
        SecItemDelete(query as CFDictionary)
        
        // Add new item
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    func getAPIKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        return key
    }
    
    func deleteAPIKey() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess
    }
}
