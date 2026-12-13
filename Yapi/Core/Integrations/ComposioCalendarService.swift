import Foundation
import AppKit
import SwiftUI

/// Optional Google Calendar through Composio (https://composio.dev).
///
/// - Off by default. Nothing here runs until he turns it on in Settings,
///   pastes his own Composio API key and clicks Connect.
/// - The key lives only in the Keychain. It is never logged, never written to
///   UserDefaults, the store or backups.
/// - Google sign-in happens on Composio's page in his own browser. Yapi never
///   sees his Google password or tokens; Composio holds them.
/// - Privacy: when on, event details he confirms (and, if he turns on
///   "Show Google events in Today", that day's events) pass through
///   Composio's servers. See docs/INTEGRATIONS.md.
/// - Yapi only creates an event after he clicks "Add to Google Calendar" on
///   a confirmation card. It never edits or deletes events.
@MainActor
final class ComposioCalendarService: ObservableObject {
    static let shared = ComposioCalendarService()

    nonisolated static let enabledKey = "yapi.composio.enabled"
    nonisolated static let showEventsKey = "yapi.composio.showEventsInToday"
    /// The AI "add to calendar" helper in the capture bar. Off by default.
    nonisolated static let assistantKey = "yapi.calendarAssistant.enabled"
    nonisolated static let userIdKey = "yapi.composio.userId"
    nonisolated static let accountIdKey = "yapi.composio.connectedAccountId"
    private static let keychainAccount = "composio-api-key"
    private static let toolkit = "googlecalendar"
    private let base = URL(string: "https://backend.composio.dev/api/v3.1")!

    enum State: Equatable {
        case off
        case needsKey
        case notConnected
        case connecting
        case connected
        case problem(String)
    }

    @Published private(set) var state: State = .off
    @Published private(set) var hasKey = false
    @Published private(set) var googleEvents: [Date: [MacCalendarService.Event]] = [:]

    private var sessionID: String?
    private var connectTask: Task<Void, Never>?
    private lazy var http: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }
    var isConnected: Bool { state == .connected }
    /// The capture bar card and task-row actions only show when this is true.
    var assistantEnabled: Bool { isEnabled && UserDefaults.standard.bool(forKey: Self.assistantKey) }
    var showsEventsInToday: Bool { isEnabled && isConnected && UserDefaults.standard.bool(forKey: Self.showEventsKey) }

    /// A random, local id for him at Composio. Not a secret, not his email.
    private var userID: String {
        if let id = UserDefaults.standard.string(forKey: Self.userIdKey) { return id }
        let id = "yapi-" + UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: Self.userIdKey)
        return id
    }

    private var accountID: String? {
        get { UserDefaults.standard.string(forKey: Self.accountIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.accountIdKey) }
    }

    init() {
        hasKey = KeychainStore.has(account: Self.keychainAccount)
        state = baseState()
    }

    private func baseState() -> State {
        guard isEnabled else { return .off }
        guard hasKey else { return .needsKey }
        return accountID == nil ? .notConnected : .connected
    }

    // MARK: - Key

    func saveKey(_ raw: String) {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        hasKey = KeychainStore.set(key, account: Self.keychainAccount)
        sessionID = nil
        state = baseState()
        Task { await refresh() }
    }

    func removeKey() {
        KeychainStore.delete(account: Self.keychainAccount)
        hasKey = false
        sessionID = nil
        accountID = nil
        googleEvents = [:]
        state = baseState()
    }

    func settingsChanged() {
        if !isEnabled {
            connectTask?.cancel()
            googleEvents = [:]
        }
        state = baseState()
        if isEnabled, hasKey { Task { await refresh() } }
    }

    // MARK: - Connection

    /// Checks Composio for an active Google Calendar connection for this user.
    func refresh() async {
        guard isEnabled, hasKey else { state = baseState(); return }
        do {
            let json = try await call("GET", "connected_accounts", query: [
                URLQueryItem(name: "user_ids", value: userID),
                URLQueryItem(name: "toolkit_slugs", value: Self.toolkit),
                URLQueryItem(name: "statuses", value: "ACTIVE")
            ])
            let items = (json as? [String: Any])?["items"] as? [[String: Any]] ?? []
            if let active = items.first(where: { ($0["status"] as? String) == "ACTIVE" }), let id = active["id"] as? String {
                accountID = id
                state = .connected
            } else {
                accountID = nil
                if state != .connecting { state = .notConnected }
            }
        } catch {
            state = .problem(Self.describe(error))
        }
    }

    /// Opens Composio's Google sign-in page in his default browser, then waits
    /// (up to 5 minutes) for the connection to turn active.
    func connect() {
        guard isEnabled, hasKey else { return }
        connectTask?.cancel()
        state = .connecting
        connectTask = Task { @MainActor in
            do {
                let session = try await ensureSession()
                let json = try await call("POST", "tool_router/session/\(session)/link", body: ["toolkit": Self.toolkit])
                guard let dict = json as? [String: Any],
                      let link = dict["redirect_url"] as? String, let url = URL(string: link),
                      let pending = dict["connected_account_id"] as? String else {
                    state = .problem(Copy.composioProblemGeneric); return
                }
                NSWorkspace.shared.open(url)
                let deadline = Date().addingTimeInterval(300)
                while Date() < deadline, !Task.isCancelled {
                    try await Task.sleep(nanoseconds: 3_000_000_000)
                    let acct = try await call("GET", "connected_accounts/\(pending)")
                    let status = (acct as? [String: Any])?["status"] as? String ?? ""
                    switch status {
                    case "ACTIVE":
                        accountID = pending
                        state = .connected
                        return
                    case "FAILED", "EXPIRED", "REVOKED":
                        state = .problem(Copy.composioProblemNotFinished)
                        return
                    default:
                        continue
                    }
                }
                if !Task.isCancelled { state = .problem(Copy.composioProblemNotFinished) }
            } catch is CancellationError {
                state = baseState()
            } catch {
                state = .problem(Self.describe(error))
            }
        }
    }

    func cancelConnect() {
        connectTask?.cancel()
        state = baseState()
    }

    /// Removes the Google Calendar connection at Composio. His key stays.
    func disconnect() async {
        connectTask?.cancel()
        if let id = accountID, hasKey {
            _ = try? await call("DELETE", "connected_accounts/\(id)")
        }
        accountID = nil
        googleEvents = [:]
        state = baseState()
    }

    // MARK: - Calendar tools (run only after his click)

    struct Created: Equatable { let link: String? }

    /// Creates one event on his primary Google Calendar. No guests, no Meet
    /// link, no emails to anyone.
    func createEvent(_ p: EventProposal) async throws -> Created {
        guard isEnabled, hasKey, isConnected else { throw ServiceError.notConnected }
        let split = EventProposalParser.split(minutes: p.durationMinutes)
        var args: [String: Any] = [
            "summary": p.title,
            "start_datetime": EventProposalParser.naiveISO(p.start),
            "timezone": TimeZone.current.identifier,
            "calendar_id": "primary",
            "send_updates": "none",
            "create_meeting_room": false,
            "event_duration_hour": split.hours,
            "event_duration_minutes": split.minutes
        ]
        if split.hours == 0 && split.minutes == 0 { args["event_duration_minutes"] = 30 }
        let data = try await execute("GOOGLECALENDAR_CREATE_EVENT", args)
        return Created(link: Self.findString("htmlLink", in: data))
    }

    /// His Google events for a day (read only), when "Show in Today" is on.
    func loadEvents(on day: Date, calendar: Calendar = .current) async {
        guard showsEventsInToday else { return }
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        do {
            let data = try await execute("GOOGLECALENDAR_EVENTS_LIST", [
                "calendarId": "primary",
                "timeMin": EventProposalParser.rfc3339(start),
                "timeMax": EventProposalParser.rfc3339(end),
                "singleEvents": true,
                "orderBy": "startTime",
                "maxResults": 50
            ])
            let items = Self.findArray("items", in: data) ?? []
            googleEvents[start] = items.compactMap { Self.event(from: $0, day: start) }
        } catch {
            ylog("google events not loaded: \(Self.describe(error))")
        }
    }

    func cachedEvents(on day: Date, calendar: Calendar = .current) -> [MacCalendarService.Event] {
        guard showsEventsInToday else { return [] }
        return googleEvents[calendar.startOfDay(for: day)] ?? []
    }

    // MARK: - HTTP

    enum ServiceError: Error {
        case notConnected
        case http(Int, String)
        case tool(String)
    }

    private func ensureSession() async throws -> String {
        if let sessionID { return sessionID }
        let json = try await call("POST", "tool_router/session", body: [
            "user_id": userID,
            "toolkits": ["enable": [Self.toolkit]],
            "manage_connections": ["enable": false],
            "workbench": ["enable": false],
            "instant": false
        ])
        guard let id = (json as? [String: Any])?["session_id"] as? String else {
            throw ServiceError.tool(Copy.composioProblemGeneric)
        }
        sessionID = id
        return id
    }

    private func execute(_ tool: String, _ arguments: [String: Any]) async throws -> Any {
        let session = try await ensureSession()
        var body: [String: Any] = ["tool_slug": tool, "arguments": arguments]
        if let accountID { body["account"] = accountID }
        let json = try await call("POST", "tool_router/session/\(session)/execute", body: body)
        guard let dict = json as? [String: Any] else { throw ServiceError.tool(Copy.composioProblemGeneric) }
        let result = dict["result_type"] as? String ?? "completed"
        if result != "completed" {
            throw ServiceError.tool((dict["error"] as? String) ?? Copy.composioProblemGeneric)
        }
        if let error = dict["error"] as? String, !error.isEmpty { throw ServiceError.tool(error) }
        return dict["data"] ?? [:]
    }

    private func call(_ method: String, _ path: String, query: [URLQueryItem] = [], body: [String: Any]? = nil) async throws -> Any {
        guard let key = KeychainStore.get(account: Self.keychainAccount) else { throw ServiceError.notConnected }
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await http.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // Never log the key or the request; only the status and a short reason.
            let message = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]).flatMap { Self.findString("message", in: $0) } ?? ""
            throw ServiceError.http(status, String(message.prefix(160)))
        }
        if data.isEmpty { return [:] }
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    // MARK: - Parsing helpers

    static func describe(_ error: Error) -> String {
        switch error {
        case ServiceError.notConnected: return Copy.composioProblemNotConnected
        case ServiceError.http(401, _), ServiceError.http(403, _): return Copy.composioProblemKey
        case ServiceError.http(let code, let message): return message.isEmpty ? String(format: Copy.composioProblemHTTP, code) : message
        case ServiceError.tool(let message): return message
        default: return Copy.composioProblemNetwork
        }
    }

    /// Finds the first value for `key` anywhere in nested JSON (Composio wraps
    /// Google's response in data / response_data).
    static func findString(_ key: String, in json: Any) -> String? {
        if let dict = json as? [String: Any] {
            if let v = dict[key] as? String { return v }
            for v in dict.values { if let found = findString(key, in: v) { return found } }
        } else if let arr = json as? [Any] {
            for v in arr { if let found = findString(key, in: v) { return found } }
        } else if let s = json as? String, s.hasPrefix("{"), let data = s.data(using: .utf8),
                  let inner = try? JSONSerialization.jsonObject(with: data) {
            return findString(key, in: inner)
        }
        return nil
    }

    static func findArray(_ key: String, in json: Any) -> [[String: Any]]? {
        if let dict = json as? [String: Any] {
            if let v = dict[key] as? [[String: Any]] { return v }
            for v in dict.values { if let found = findArray(key, in: v) { return found } }
        } else if let s = json as? String, s.hasPrefix("{"), let data = s.data(using: .utf8),
                  let inner = try? JSONSerialization.jsonObject(with: data) {
            return findArray(key, in: inner)
        }
        return nil
    }

    private static func event(from item: [String: Any], day: Date) -> MacCalendarService.Event? {
        guard (item["status"] as? String) != "cancelled" else { return nil }
        let id = item["id"] as? String ?? UUID().uuidString
        let title = (item["summary"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? Copy.macCalendarUntitled
        let startDict = item["start"] as? [String: Any] ?? [:]
        let endDict = item["end"] as? [String: Any] ?? [:]
        let iso = ISO8601DateFormatter()
        if let s = (startDict["dateTime"] as? String).flatMap(iso.date(from:)) {
            let e = (endDict["dateTime"] as? String).flatMap(iso.date(from:)) ?? s.addingTimeInterval(1800)
            return .init(id: "g-" + id, title: title, start: s, end: e, isAllDay: false, calendarName: Copy.googleCalendarName, color: DesignTokens.Colors.accent)
        }
        if startDict["date"] != nil {
            let end = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day
            return .init(id: "g-" + id, title: title, start: day, end: end, isAllDay: true, calendarName: Copy.googleCalendarName, color: DesignTokens.Colors.accent)
        }
        return nil
    }
}
