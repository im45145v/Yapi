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
        let start = calendar.startOfDay(for: day)
        return events(in: [start], calendar: calendar)[start] ?? []
    }

    /// Events for several days with one read of the store, keyed by start of
    /// day. An event across midnight is listed on every day it touches.
    /// Empty when off.
    func events(in days: [Date], calendar: Calendar = .current) -> [Date: [Event]] {
        guard canRead, !days.isEmpty else { return [:] }
        let starts = days.map { calendar.startOfDay(for: $0) }
        guard let first = starts.min(), let last = starts.max() else { return [:] }
        let end = CalendarEventLayout.bounds(of: last, calendar: calendar).end
        var out: [Date: [Event]] = [:]
        for event in read(from: first, to: end) {
            for day in CalendarEventLayout.days(for: event.start, end: event.end, among: starts, calendar: calendar) {
                out[day, default: []].append(event)
            }
        }
        for key in out.keys {
            out[key]?.sort { CalendarEventLayout.ordered(($0.isAllDay, $0.start, $0.title), ($1.isAllDay, $1.start, $1.title)) }
        }
        return out
    }

    private func read(from start: Date, to end: Date) -> [Event] {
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
    }
}
