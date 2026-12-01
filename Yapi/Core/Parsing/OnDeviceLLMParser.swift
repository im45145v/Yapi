import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Why the on-device model can or can't be used right now. Shown in Settings
/// in plain words. None of these are errors: rules always take over.
enum OnDeviceModelStatus: Equatable {
    case available
    case turnedOffInYapi
    case needsNewerMacOS        // running on macOS < 26
    case deviceNotEligible      // Mac can't run Apple Intelligence (e.g. Intel)
    case appleIntelligenceOff   // supported, but switched off in System Settings
    case modelNotReady          // still downloading / preparing
    case builtWithoutSDK        // compiled with an Xcode that has no FoundationModels
    case unknown

    var isAvailable: Bool { self == .available }

    var message: String {
        switch self {
        case .available: return Copy.parserStatusAvailable
        case .turnedOffInYapi: return Copy.parserStatusTurnedOff
        case .needsNewerMacOS: return Copy.parserStatusNeedsMacOS
        case .deviceNotEligible: return Copy.parserStatusNotEligible
        case .appleIntelligenceOff: return Copy.parserStatusAIOff
        case .modelNotReady: return Copy.parserStatusNotReady
        case .builtWithoutSDK: return Copy.parserStatusNoSDK
        case .unknown: return Copy.parserStatusUnknown
        }
    }
}

/// Apple Foundation Models parser (the on-device model behind Apple Intelligence).
///
/// - Runs fully on this Mac. No API key, no network, no cost.
/// - Needs macOS 26+, an Apple silicon Mac with Apple Intelligence turned on,
///   and an Xcode 26+ SDK at build time. Everything is behind `canImport` and
///   `#available`, so older Xcodes/macOS still build and run with the rule parser.
/// - Uses guided generation (`@Generable`) so the output is a typed struct,
///   not free text that has to be scraped.
final class OnDeviceLLMParser: TaskParser {
    var parserName: String { "On-device AI" }

    /// Max time we'll wait for the model before quietly keeping the rule result.
    var timeout: TimeInterval = 8

    var isAvailable: Bool { Self.systemStatus().isAvailable }

    /// Live status from the system, checked every time (it can change while
    /// the app runs, e.g. the model finishes downloading).
    static func systemStatus() -> OnDeviceModelStatus {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .deviceNotEligible
            case .unavailable(.appleIntelligenceNotEnabled):
                return .appleIntelligenceOff
            case .unavailable(.modelNotReady):
                return .modelNotReady
            case .unavailable:
                return .unknown
            @unknown default:
                return .unknown
            }
        } else {
            return .needsNewerMacOS
        }
        #else
        return .builtWithoutSDK
        #endif
    }

    /// Returns the model's draft merged over the rule parse.
    func parse(_ input: String) async throws -> ParsedTaskData {
        let rules = RuleBasedParser().parseNow(input)
        return try await refine(input, rules: rules)
    }

    /// Refines an existing rule parse. Throws if the model is unavailable,
    /// times out, or refuses; callers keep the rule result in that case.
    func refine(_ input: String, rules: ParsedTaskData, now: Date = Date()) async throws -> ParsedTaskData {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rules }
        guard Self.systemStatus().isAvailable else { throw ParserError.unavailable }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let draft = try await withTimeout(seconds: timeout) {
                try await Self.generateDraft(for: trimmed, now: now)
            }
            return ParseMerger.merge(rules: rules, draft: draft, input: trimmed, now: now)
        }
        #endif
        throw ParserError.unavailable
    }

    /// Loads the model into memory ahead of time so the first parse is quick.
    /// Safe to call often; does nothing when unavailable.
    static func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard systemStatus().isAvailable else { return }
            let session = LanguageModelSession(instructions: instructions)
            session.prewarm()
        }
        #endif
    }

    // MARK: - Foundation Models

    static let instructions = """
    You turn one quick, messy note into a task for Yapi, a calm planner for someone with ADHD.
    Rules:
    - title: copy the user's own words. Keep the first verb and every name exactly as written (for example "Email Ashish Malla", "Ask why Prem is not responding"). Only remove filler like "remind me to" and date, time and duration words. Never summarise, never replace the ask with a generic phrase, never add facts.
    - folder: university for classes, IIM Ranchi, BIPA, DIPL, marketing, analytics, assignments, exams.
      work for jobs, interviews, resumes, engineering, code, pull requests, MBA projects.
      friends for hackathons, community events, meetups, hanging out.
      relationships for family, mom, sister, partner.
      inbox when unsure.
    - people: only names of people written in the note, exactly as written. Never include verbs like email, ask, call or text in a name. Empty if none. Never guess.
    - dayOffset: 0 for today, 1 for tomorrow, and so on. -1 when no day is mentioned.
    - hour and minute: 24 hour clock time if a time or part of day is mentioned (morning 9, afternoon 15, evening 18, tonight 20). hour -1 when no time is mentioned.
    """

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func generateDraft(for input: String, now: Date) async throws -> ModelDraft {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = """
        Now: \(promptDate(now)).
        Note: \(input)
        """
        let options = GenerationOptions(temperature: 0.1)
        do {
            let response = try await session.respond(to: prompt, generating: YapiTaskDraft.self, options: options)
            let d = response.content
            return ModelDraft(
                title: d.title,
                folderKey: d.folder.rawValue,
                people: d.people,
                dayOffset: d.dayOffset,
                hour: d.hour,
                minute: d.minute
            )
        } catch let error as LanguageModelSession.GenerationError {
            // Guardrails, unsupported language, context size, etc. Not the user's problem.
            throw ParserError.parsingFailed(String(describing: error))
        }
    }
    #endif

    private static func promptDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        return f.string(from: date)
    }

    // MARK: - Timeout

    private func withTimeout<T: Sendable>(seconds: TimeInterval, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw ParserError.timedOut
            }
            guard let first = try await group.next() else { throw ParserError.timedOut }
            group.cancelAll()
            return first
        }
    }
}

#if canImport(FoundationModels)
/// Guided-generation schema. The framework constrains decoding to this shape.
/// Sentinel -1 values are used instead of optionals to keep the schema simple.
@available(macOS 26.0, *)
@Generable
struct YapiTaskDraft {
    @Guide(description: "The user's own words with the first verb and names kept, minus date, time and duration words")
    var title: String

    @Guide(description: "Area of life this task belongs to")
    var folder: YapiFolderChoice

    @Guide(description: "Names of people written in the note, exactly as written, without verbs. Empty if none.")
    var people: [String]

    @Guide(description: "Days from today: 0 today, 1 tomorrow, -1 if no day mentioned", .range(-1...60))
    var dayOffset: Int

    @Guide(description: "Hour on a 24 hour clock, -1 if no time mentioned", .range(-1...23))
    var hour: Int

    @Guide(description: "Minute of the hour, 0 if not mentioned", .range(0...59))
    var minute: Int
}

@available(macOS 26.0, *)
@Generable
enum YapiFolderChoice: String {
    case university
    case work
    case friends
    case relationships
    case inbox
}
#endif
