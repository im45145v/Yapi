import Foundation
import EventKit
import SwiftUI

/// Optional, read-only view of the calendars on this Mac (EventKit). If his
/// Google Calendar is added in System Settings > Internet Accounts, its
/// events are already in the Mac Calendar store and show up here too, with
/// no Google sign-in, OAuth or keys inside Yapi.
///
/// - Off by default (Settings toggle). Nothing is read until he turns it on
///   and macOS asks for Calendar access.
/// - Read only: Yapi never creates, edits or deletes events.
/// - Nothing leaves the Mac. Events are not copied into Yapi's store.
@MainActor
final class MacCalendarService: ObservableObject {
    static let shared = MacCalendarService()
    nonisolated static let enabledKey = "yapi.macCalendar.enabled"

    struct Event: Identifiable, Hashable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let calendarName: String
        let color: Color
    }

    @Published private(set) var status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    private let store = EKEventStore()

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }
    var hasAccess: Bool { status == .fullAccess }
    var canRead: Bool { isEnabled && hasAccess }

    func refresh() {
        status = EKEventStore.authorizationStatus(for: .event)
    }

    /// Asks macOS once (the system prompt). Returns true when readable.
    func requestAccess() async -> Bool {
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            // Denied or restricted: just read the status below.
        }
        refresh()
        return hasAccess
    }

    /// Events touching that day, sorted, all-day first. Empty when off.
    func events(on day: Date, calendar: Calendar = .current) -> [Event] {
        guard canRead else { return [] }
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap { e -> Event? in
            guard let s = e.startDate, let en = e.endDate else { return nil }
            let name = e.calendar?.title ?? ""
            let color = e.calendar?.cgColor.map { Color(cgColor: $0) } ?? DesignTokens.Colors.textTertiary
            return Event(
                id: "\(e.calendarItemIdentifier)-\(s.timeIntervalSince1970)",
                title: (e.title ?? "").isEmpty ? Copy.macCalendarUntitled : (e.title ?? ""),
                start: s, end: en, isAllDay: e.isAllDay,
                calendarName: name, color: color
            )
        }
        .sorted { a, b in
            if a.isAllDay != b.isAllDay { return a.isAllDay }
            return a.start < b.start
        }
    }
}
