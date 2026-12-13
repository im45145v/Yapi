import Foundation
import Security

// NOT WIRED IN. Kept only as a placeholder for a possible future opt-in.
// Yapi needs no API key: on-device AI + rules cover parsing. This class is not
// referenced by ParserService and has no UI. If it is ever enabled, it must:
// stay off by default, send only the captured sentence (never usage or journal
// data), and keep the key in the Keychain.

final class RemoteLLMParser: TaskParser {
    var parserName: String { "Remote AI (not enabled)" }

    private let keychainService = "com.yapi.apikey"
    private let keychainAccount = "remote-llm"

    var isAvailable: Bool { false }

    func parse(_ input: String) async throws -> ParsedTaskData {
        throw ParserError.unavailable
    }

    // MARK: - Keychain (unused for now)

    @discardableResult
    func deleteAPIKey() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
