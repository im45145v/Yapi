import SwiftUI
import SwiftData

/// A calm week and month view he opens on purpose (sidebar, menu bar, or
/// yapi://calendar). Never opens by itself. Clicking a day opens that day's
/// timeline in Today. Habits show as a small repeat mark with how many were
/// checked off, never as "missed". Mac Calendar events (and Google events
/// Yapi already loaded) show read only, when he turned them on in Settings.
struct CalendarView: View {
    @EnvironmentObject var appState: AppState
    @Query(filter: #Predicate<TaskItem> { !$0.isResting }, sort: \TaskItem.createdAt)
    private var tasks: [TaskItem]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    /// Optional, read-only, off by default (Settings).
    @ObservedObject private var macCalendar = MacCalendarService.shared
    @ObservedObject private var composio = ComposioCalendarService.shared

    @State private var anchor = Date()

    private var cal: Calendar { Calendar.current }
    /// Monday-first week, whatever the region says, matching the editor.
    private let weekOrder = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let byDay = tasksByDay()
            let events = eventsByDay(appState.calendarMode == .month ? monthDays : weekDays)
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    header
                    if appState.calendarMode == .month {
                        monthGrid(byDay: byDay, events: events, now: context.date)
                    } else {
                        WeekGrid(days: weekDays, byDay: byDay, events: events, habits: habits, now: context.date)
                    }
                    HabitListCard()
                }
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.sectionCalendar)
                    .font(DesignTokens.Typography.hero)
                Text(appState.calendarMode == .month ? Format.monthYear(anchor) : weekTitle)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Picker("", selection: $appState.calendarMode) {
                Text(Copy.calendarWeek).tag(CalendarMode.week)
                Text(Copy.calendarMonth).tag(CalendarMode.month)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)
            HStack(spacing: 2) {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }
                    .help(Copy.calendarPrev)
                    .accessibilityLabel(Copy.calendarPrev)
                Button(Copy.calendarToday) { anchor = Date() }
                Button { move(1) } label: { Image(systemName: "chevron.right") }
                    .help(Copy.calendarNext)
                    .accessibilityLabel(Copy.calendarNext)
            }
            .buttonStyle(.borderless)
        }
    }

    private var weekTitle: String {
        guard let first = weekDays.first, let last = weekDays.last else { return "" }
        return String(format: Copy.calendarWeekRange, Format.day(first), Format.day(last))
    }

    private func move(_ step: Int) {
        let unit: Calendar.Component = appState.calendarMode == .month ? .month : .weekOfYear
        anchor = cal.date(byAdding: unit, value: step, to: anchor) ?? anchor
    }

    // MARK: - Data

    private func tasksByDay() -> [Date: [TaskItem]] {
        var out: [Date: [TaskItem]] = [:]
        for task in tasks {
            guard let day = task.day else { continue }
            out[day, default: []].append(task)
        }
        for key in out.keys {
            out[key]?.sort { ($0.scheduledTime ?? $0.createdAt) < ($1.scheduledTime ?? $1.createdAt) }
        }
        return out
    }

    /// Read-only calendar events per day (Mac Calendar, plus Google events
    /// already loaded for Today), the same meeting shown once.
    private func eventsByDay(_ days: [Date]) -> [Date: [MacCalendarService.Event]] {
        var out = macCalendar.events(in: days)
        for day in days.map({ cal.startOfDay(for: $0) }) {
            let google = composio.cachedEvents(on: day)
            guard !google.isEmpty else { continue }
            let merged = CalendarEventLayout.deduped((out[day] ?? []) + google) {
                CalendarEventLayout.dedupeKey(title: $0.title, start: $0.start, isAllDay: $0.isAllDay)
            }
            out[day] = merged.sorted { CalendarEventLayout.ordered(($0.isAllDay, $0.start, $0.title), ($1.isAllDay, $1.start, $1.title)) }
        }
        return out
    }

    private var monthDays: [Date] {
        let comps = cal.dateComponents([.year, .month], from: anchor)
        let first = cal.date(from: comps) ?? cal.startOfDay(for: anchor)
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        return (0..<count).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }

    private func mondayOfWeek(_ date: Date) -> Date {
        let start = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: start) // 1 = Sunday
        let back = (weekday + 5) % 7
        return cal.date(byAdding: .day, value: -back, to: start) ?? start
    }

    private var weekDays: [Date] {
        let monday = mondayOfWeek(anchor)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    // MARK: - Month

    private func monthGrid(byDay: [Date: [TaskItem]], events: [Date: [MacCalendarService.Event]], now: Date) -> some View {
        let comps = cal.dateComponents([.year, .month], from: anchor)
        let first = cal.date(from: comps) ?? cal.startOfDay(for: anchor)
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for i in 0..<count { cells.append(cal.date(byAdding: .day, value: i, to: first)) }
        while cells.count % 7 != 0 { cells.append(nil) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(weekOrder, id: \.self) { d in
                    Text(Copy.weekdayShort[d - 1])
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        MonthDayCell(day: day,
                                     tasks: byDay[cal.startOfDay(for: day)] ?? [],
                                     events: events[cal.startOfDay(for: day)] ?? [],
                                     habits: habits.filter { $0.occurs(on: day) && !$0.isSkipped(on: day) },
                                     now: now)
                            .onTapGesture { appState.openDay(day) }
                            .accessibilityAction { appState.openDay(day) }
                    } else {
                        Color.clear.frame(height: 70)
                    }
                }
            }
        }
        .glassCard()
    }
}

// MARK: - Month cell

private struct MonthDayCell: View {
    let day: Date
    let tasks: [TaskItem]
    let events: [MacCalendarService.Event]
    let habits: [Habit]
    let now: Date
    @State private var hovering = false

    var body: some View {
        let cal = Calendar.current
        let isToday = cal.isDate(day, inSameDayAs: now)
        let isPast = cal.startOfDay(for: day) < cal.startOfDay(for: now)
        let open = tasks.filter { !$0.completed }
        let done = tasks.filter { $0.completed }
        let habitsDone = habits.filter { $0.isDone(on: day) }.count

        VStack(alignment: .leading, spacing: 4) {
            Text("\(cal.component(.day, from: day))")
                .font(isToday ? DesignTokens.Typography.captionBold : DesignTokens.Typography.caption)
                .foregroundStyle(isToday ? Color.white : (isPast ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary))
                .frame(width: 20, height: 20)
                .background(isToday ? AnyShapeStyle(DesignTokens.Colors.accentGradient) : AnyShapeStyle(Color.clear), in: Circle())
            HStack(spacing: 3) {
                ForEach(open.prefix(4)) { task in
                    Circle().fill(DesignTokens.Colors.folder(task.inferredFolder)).frame(width: 6, height: 6)
                }
                ForEach(done.prefix(max(0, 4 - open.count))) { task in
                    Circle().strokeBorder(DesignTokens.Colors.folder(task.inferredFolder).opacity(0.6), lineWidth: 1).frame(width: 6, height: 6)
                }
                if tasks.count > 4 {
                    Text(String(format: Copy.calendarMore, tasks.count - 4))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
            .frame(height: 8)
            if !events.isEmpty {
                // Read-only events from his calendars: a quiet count, no detail.
                HStack(spacing: 3) {
                    Image(systemName: "calendar")
                        .font(.system(size: 8, weight: .bold))
                    Text("\(events.count)")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                }
                .foregroundStyle(DesignTokens.Colors.textSecondary.opacity(isPast ? 0.6 : 1))
                .help(eventsHelp)
            }
            if !habits.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "repeat")
                        .font(.system(size: 8, weight: .bold))
                    // Past and today: how many were checked off. Never how many weren't.
                    Text(isPast || isToday ? "\(habitsDone)/\(habits.count)" : "\(habits.count)")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                }
                .foregroundStyle(DesignTokens.Colors.success.opacity(habitsDone > 0 ? 1 : 0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.07 : (isToday ? 0.05 : 0.025)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm, style: .continuous)
                .strokeBorder(isToday ? DesignTokens.Colors.accent.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help(Copy.calendarOpenDay)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(isToday ? Copy.whenToday : "")
        .accessibilityAddTraits(.isButton)
    }

    private var eventsHelp: String {
        events.prefix(4).map { e in
            e.isAllDay ? e.title : "\(Format.time(e.start)) \(e.title)"
        }.joined(separator: "\n")
    }

    private var accessibilityText: String {
        var parts = [Format.longDay(day), tasks.count == 1 ? Copy.calendarDayOneTask : String(format: Copy.calendarDayTasks, tasks.count)]
        if !events.isEmpty {
            parts.append(events.count == 1 ? Copy.calendarDayOneEvent : String(format: Copy.calendarDayEvents, events.count))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Week (light time grid)

private struct WeekGrid: View {
    let days: [Date]
    let byDay: [Date: [TaskItem]]
    /// Read-only events from his calendars, by start of day.
    let events: [Date: [MacCalendarService.Event]]
    let habits: [Habit]
    let now: Date
    @EnvironmentObject var appState: AppState

    private let hourHeight: CGFloat = 32
    private let labelWidth: CGFloat = 44

    /// One block on the grid.
    private struct Block: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let color: Color
        let isHabit: Bool
        let done: Bool
        var task: TaskItem? = nil
        var habit: Habit? = nil
        /// A read-only calendar event: no done, no menu but "Open this day".
        var event: MacCalendarService.Event? = nil
    }

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    private var cal: Calendar { Calendar.current }

    private func blocks(on day: Date) -> [Block] {
        var out: [Block] = []
        for task in byDay[cal.startOfDay(for: day)] ?? [] {
            guard let start = task.scheduledTime else { continue }
            out.append(Block(id: task.id.uuidString, title: task.title, start: start,
                             end: task.endTime ?? start.addingTimeInterval(1800),
                             color: DesignTokens.Colors.folder(task.inferredFolder), isHabit: false, done: task.completed, task: task))
        }
        for habit in habits where habit.occurs(on: day) {
            guard let at = habit.recurrence.time(on: day) else { continue }
            out.append(Block(id: habit.id.uuidString, title: habit.title, start: at, end: at.addingTimeInterval(15 * 60),
                             color: DesignTokens.Colors.success, isHabit: true, done: habit.isDone(on: day), habit: habit))
        }
        for event in events[cal.startOfDay(for: day)] ?? [] where !event.isAllDay {
            guard let part = CalendarEventLayout.clamp(start: event.start, end: event.end, to: day, calendar: cal) else { continue }
            // Short or zero-length events still get a readable block.
            let end = max(part.end, part.start.addingTimeInterval(15 * 60))
            out.append(Block(id: "event-\(event.id)", title: event.title, start: part.start, end: end,
                             color: event.color, isHabit: false, done: false, event: event))
        }
        return out.sorted { $0.start < $1.start }
    }

    private struct Untimed: Identifiable {
        let id: String
        let title: String
        let isHabit: Bool
        let done: Bool
        var eventColor: Color? = nil
    }

    private func untimed(on day: Date) -> [Untimed] {
        var out: [Untimed] = []
        for event in events[cal.startOfDay(for: day)] ?? [] where event.isAllDay {
            out.append(Untimed(id: "event-\(event.id)", title: event.title, isHabit: false, done: false, eventColor: event.color))
        }
        for habit in habits where habit.occurs(on: day) && habit.recurrence.time(on: day) == nil {
            out.append(Untimed(id: habit.id.uuidString, title: habit.title, isHabit: true, done: habit.isDone(on: day)))
        }
        for task in byDay[cal.startOfDay(for: day)] ?? [] where task.scheduledTime == nil {
            out.append(Untimed(id: task.id.uuidString, title: task.title, isHabit: false, done: task.completed))
        }
        return out
    }

    /// Hours shown: 7 AM to 11 PM, stretched if something sits outside.
    /// A block ending at or after midnight needs the 11 PM row (see
    /// CalendarEventLayout.hourRows), not hour 0.
    private var hourRange: ClosedRange<Int> {
        var rows: [ClosedRange<Int>] = []
        for day in days {
            for b in blocks(on: day) {
                rows.append(CalendarEventLayout.hourRows(start: b.start, end: b.end, day: day, calendar: cal))
            }
        }
        return CalendarEventLayout.visibleHours(rows)
    }

    var body: some View {
        let range = hourRange
        let height = CGFloat(range.count) * hourHeight
        VStack(alignment: .leading, spacing: 8) {
            // Day headers + any-time row
            HStack(alignment: .top, spacing: 4) {
                Color.clear.frame(width: labelWidth, height: 1)
                ForEach(days, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(Format.weekdayShort(day))
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                            Text("\(cal.component(.day, from: day))")
                                .font(DesignTokens.Typography.captionBold)
                                .foregroundStyle(cal.isDate(day, inSameDayAs: now) ? DesignTokens.Colors.accent : DesignTokens.Colors.textPrimary)
                                .accessibilityValue(cal.isDate(day, inSameDayAs: now) ? Copy.whenToday : "")
                        }
                        let items = untimed(on: day)
                        ForEach(Array(items.prefix(3))) { item in
                            HStack(spacing: 3) {
                                Image(systemName: item.eventColor != nil ? "calendar" : (item.isHabit ? (item.done ? "checkmark.circle.fill" : "repeat") : (item.done ? "checkmark" : "circle")))
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(item.eventColor ?? (item.isHabit ? DesignTokens.Colors.success : DesignTokens.Colors.textTertiary))
                                    .accessibilityLabel(item.eventColor != nil ? Copy.a11yCalendarEvent : (item.isHabit ? Copy.a11yHabit : Copy.a11yTask))
                                Text(item.title)
                                    .font(.system(size: 10, design: .rounded))
                                    .lineLimit(1)
                                    .foregroundStyle(item.done ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                                    .accessibilityValue(item.done ? Copy.a11yDone : "")
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if items.count > 3 {
                            Text(String(format: Copy.calendarMore, items.count - 3))
                                .font(.system(size: 9.5, design: .rounded))
                                .foregroundStyle(DesignTokens.Colors.textTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { appState.openDay(day) }
                    .help(Copy.calendarOpenDay)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { appState.openDay(day) }
                }
            }

            // Time grid
            HStack(alignment: .top, spacing: 4) {
                VStack(spacing: 0) {
                    ForEach(Array(range), id: \.self) { hour in
                        Text(Recurrence.clockText(hour: hour, minute: 0))
                            .font(.system(size: 9.5, design: .rounded))
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                            .frame(width: labelWidth, height: hourHeight, alignment: .topTrailing)
                    }
                }
                ForEach(days, id: \.self) { day in
                    dayColumn(day, range: range, height: height)
                }
            }
        }
        .glassCard()
    }

    private func dayColumn(_ day: Date, range: ClosedRange<Int>, height: CGFloat) -> some View {
        let dayStart = cal.date(bySettingHour: range.lowerBound, minute: 0, second: 0, of: day) ?? day
        let items = blocks(on: day)
        let isToday = cal.isDate(day, inSameDayAs: now)
        return ZStack(alignment: .topLeading) {
            // Hour lines, very light.
            VStack(spacing: 0) {
                ForEach(Array(range), id: \.self) { _ in
                    Rectangle().fill(Color.primary.opacity(0.05)).frame(height: 1)
                    Spacer(minLength: 0).frame(height: hourHeight - 1)
                }
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, block in
                // Readable overlaps: nudge right by how many earlier blocks are still running.
                let stack = items[..<index].filter { $0.end > block.start }.count
                let y = max(0, CGFloat(block.start.timeIntervalSince(dayStart) / 3600) * hourHeight)
                // Never past the bottom of the column (midnight).
                let shownEnd = min(block.end, CalendarEventLayout.bounds(of: day, calendar: cal).end)
                let h = max(16, CGFloat(shownEnd.timeIntervalSince(block.start) / 3600) * hourHeight - 2)
                blockView(block)
                    .contextMenu { blockMenu(block, day: day) }
                    .frame(height: h, alignment: .top)
                    .padding(.leading, CGFloat(min(stack, 2)) * 8)
                    .offset(y: y)
            }
            if isToday {
                let y = CGFloat(now.timeIntervalSince(dayStart) / 3600) * hourHeight
                if y >= 0 && y <= height {
                    Rectangle()
                        .fill(DesignTokens.Colors.accentGradient)
                        .frame(height: 2)
                        .offset(y: y)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(Color.primary.opacity(isToday ? 0.035 : 0.015), in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { appState.openDay(day) }
    }

    /// Quick done / not done / tomorrow, right on the grid. No shame either way.
    @ViewBuilder
    private func blockMenu(_ block: Block, day: Date) -> some View {
        if block.event != nil {
            // Read only: Yapi never changes his calendar events.
            EmptyView()
        } else if let task = block.task {
            Button(task.completed ? Copy.calendarNotDone : Copy.calendarDone) {
                if task.completed {
                    task.reopen()
                } else {
                    task.complete()
                    NotificationService.shared.cancelReminders(for: task)
                    companion.reactToTaskCompletion(task)
                }
                try? modelContext.save()
            }
            if !task.completed {
                Button(Copy.calendarTomorrow) {
                    task.moveToTomorrow()
                    NotificationService.shared.scheduleReminders(for: task)
                    try? modelContext.save()
                }
            }
        } else if let habit = block.habit {
            Button(habit.isDone(on: day) ? Copy.habitUndoDone : Copy.habitMarkDone) {
                toggleHabit(habit, on: day, context: modelContext, companion: companion)
            }
        }
        Button(Copy.calendarOpenDay) { appState.openDay(day) }
    }

    private func blockView(_ block: Block) -> some View {
        HStack(spacing: 3) {
            if block.isHabit {
                Image(systemName: block.done ? "checkmark.circle.fill" : "repeat")
                    .font(.system(size: 7, weight: .bold))
                    .accessibilityLabel(Copy.a11yHabit)
            } else if block.event != nil {
                Image(systemName: "calendar")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(block.color)
                    .accessibilityLabel(Copy.a11yCalendarEvent)
            }
            Text(block.title)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .lineLimit(2)
                .accessibilityValue(block.done ? Copy.a11yDone : "")
            Spacer(minLength: 0)
        }
        .foregroundStyle(block.done ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(block.color.opacity(block.done ? 0.08 : (block.event != nil ? 0.12 : 0.2)), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(block.color.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: block.isHabit ? [2, 2] : []))
        )
        .help(block.event.map { e in
            String(format: Copy.macCalendarRange, Format.time(e.start), Format.time(e.end), e.calendarName)
        } ?? block.title)
    }
}
