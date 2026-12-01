import Foundation
import SwiftUI

/// Parsing priority:
/// 1. Rule-based, instantly, on every keystroke (always available, no key).
/// 2. On-device Apple Foundation Models refines it when available (PRIMARY
///    understanding, still fully on this Mac).
/// 3. Remote API: not wired in. Off by default and not exposed in the UI.
///
/// Capture never waits on any of this: saving works with whatever is ready.
@MainActor
final class ParserService: ObservableObject {
    static let onDeviceEnabledKey = "yapi.parser.onDeviceEnabled"

    @Published private(set) var status: OnDeviceModelStatus = .unknown
    @Published private(set) var lastSource: ParseSource = .rules
    @Published private(set) var isRefining = false

    private let rules = RuleBasedParser()
    private let onDevice = OnDeviceLLMParser()

    init() {
        if UserDefaults.standard.object(forKey: Self.onDeviceEnabledKey) == nil {
            UserDefaults.standard.set(true, forKey: Self.onDeviceEnabledKey)
        }
        refreshStatus()
    }

    var onDeviceEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.onDeviceEnabledKey)
    }

    func refreshStatus() {
        status = onDeviceEnabled ? OnDeviceLLMParser.systemStatus() : .turnedOffInYapi
    }

    func prewarm() {
        refreshStatus()
        if status.isAvailable { OnDeviceLLMParser.prewarm() }
    }

    /// Instant rule parse for live chips.
    func quickParse(_ input: String) -> ParsedTaskData {
        rules.parseNow(input)
    }

    /// Best available parse. Falls back to rules on any problem; never throws.
    /// `timeout` caps the wait (hands-free capture uses a short one).
    func refine(_ input: String, base: ParsedTaskData? = nil, timeout: TimeInterval = 8) async -> ParsedTaskData {
        let rulesResult = base ?? rules.parseNow(input)
        refreshStatus()
        guard status.isAvailable else {
            lastSource = .rules
            return rulesResult
        }
        isRefining = true
        defer { isRefining = false }
        onDevice.timeout = timeout
        do {
            let refined = try await onDevice.refine(input, rules: rulesResult)
            lastSource = .onDevice
            return refined
        } catch {
            lastSource = .rules
            return rulesResult
        }
    }

    /// The parser chain in priority order, for Settings.
    var availableParsers: [String] {
        var list: [String] = []
        if status.isAvailable { list.append(onDevice.parserName) }
        list.append(rules.parserName)
        return list
    }
}
