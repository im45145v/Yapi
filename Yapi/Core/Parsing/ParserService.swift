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
        guard status.isAvailable, Self.looksLatin(input) else {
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

    // MARK: - Several tasks in one stretch

    /// "Spelled your way" corrections, then the text to parse.
    func corrected(_ raw: String) -> String {
        SpellingCorrections.apply(SpellingCorrections.load(), to: raw)
    }

    /// The parts of one stretch that are separate tasks (after corrections).
    /// One element when there is no clear boundary.
    func segments(_ raw: String) -> [String] {
        let text = corrected(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        return TaskSplitter.split(text)
    }

    /// Instant rule parse of every part, for live preview.
    func quickParseMany(_ raw: String) -> [ParsedTaskData] {
        segments(raw).map { rules.parseNow($0) }
    }

    /// Refines each part with the on-device model inside one time budget.
    /// Parts the budget doesn't reach keep their rule parse (still saved).
    func refineMany(_ parts: [String], bases: [ParsedTaskData], budget: TimeInterval) async -> [ParsedTaskData] {
        var out = bases
        let started = Date()
        for (i, part) in parts.enumerated() where i < bases.count {
            let left = budget - Date().timeIntervalSince(started)
            guard left > 0.4 else { break }
            out[i] = await refine(part, base: bases[i], timeout: left)
        }
        return out
    }

    /// True when the text is mostly Latin script. The on-device model is only
    /// asked to tidy English; other languages keep his own words untouched.
    nonisolated static func looksLatin(_ text: String) -> Bool {
        var latin = 0, other = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            if scalar.value <= 0x024F { latin += 1 } else { other += 1 }
        }
        return other * 10 <= (latin + other) * 3
    }

    /// The parser chain in priority order, for Settings.
    var availableParsers: [String] {
        var list: [String] = []
        if status.isAvailable { list.append(onDevice.parserName) }
        list.append(rules.parserName)
        return list
    }
}
