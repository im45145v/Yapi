import SwiftUI
import SwiftData

/// One vertical day, with a clear Now line. No calendar grid, no red.
/// Shows today by default, or the day picked in Calendar (appState.viewingDay).
/// Habits sit apart from tasks (green dashed, repeat mark); timed ones join the river.
/// Named `DayTimelineView` so it never shadows SwiftUI's own `TimelineView`.
struct DayTimelineView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState

    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting },
           sort: \TaskItem.scheduledTime)
    private var openTasks: [TaskItem]

    @Query(filter: #Predicate<TaskItem> { $0.completed },
           sort: \TaskItem.completedAt, order: .reverse)
    private var doneTasks: [TaskItem]

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    /// Optional, read-only, off by default (Settings).
    @ObservedObject private var macCalendar = MacCalendarService.shared
    @ObservedObject private var composio = ComposioCalendarService.shared
    // Tomorrow's first thing, picked last evening (off by default).
    @AppStorage(FirstThingLogic.enabledKey) private var firstThingOn = false
    @AppStorage(FirstThingLogic.taskIDKey) private var firstThingID = ""
    @AppStorage(FirstThingLogic.forDayKey) private var firstThingForDay = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tasks from earlier days, folded while the welcome back card shows.
    @State private var earlierDaysOpen = false
    /// Calendar events past the first three, folded until opened.
    @State private var moreEventsOpen = false

    /// Set by Back to today, so that day change scrolls; a day arrow does not.
    @State private var scrollAfterDayChange = false

    /// Today opens on the Now line, so what is on now is in view.
    private static let nowLineID = "today-now-line"
    /// The top of the page, where the welcome back card appears.
    private static let topID = "today-top"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        // Google events (Composio) only when he turned that on; refreshed per day shown.
        .task(id: appState.viewingDay) {
            guard composio.showsEventsInToday else { return }
            await composio.loadEvents(on: appState.viewingDay ?? Date())
        }
        .onAppear { FirstThingStore.clearIfStale(context: modelContext) }
    }

    /// A task or a timed habit, in time order on the river.
    private enum RiverItem: Identifiable {
        case task(TaskItem, overlaps: Bool)
        case habit(Habit, at: Date)

        var id: String {
            switch self {
            case .task(let t, _): return "t-" + t.id.uuidString
            case .habit(let h, _): return "h-" + h.id.uuidString
            }
        }
        var start: Date {
            switch self {
            case .task(let t, _): return t.scheduledTime ?? .distantPast
            case .habit(_, let at): return at
            }
        }
        var end: Date {
            switch self {
            case .task(let t, _): return t.endTime ?? start
            case .habit(_, let at): return at.addingTimeInterval(15 * 60)
            }
        }
    }

    private func content(now: Date) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let day = appState.viewingDay.map { cal.startOfDay(for: $0) } ?? today
        let isToday = day == today

        let timedTasks = openTasks.filter { $0.scheduledTime != nil && $0.isOn(day: day) }
            .sorted { ($0.scheduledTime ?? now) < ($1.scheduledTime ?? now) }
        // Overlaps stay readable: a later block that starts before the one
        // above ends is nudged in and says so, instead of hiding behind it.
        var items: [RiverItem] = []
        var latestEnd: Date?
        for task in timedTasks {
            let start = task.scheduledTime ?? now
            let overlaps = latestEnd.map { start < $0 } ?? false
            items.append(.task(task, overlaps: overlaps))
            let end = task.endTime ?? start
            latestEnd = max(latestEnd ?? end, end)
        }
        let todaysHabits = habits.filter { $0.occurs(on: day) }
        for habit in todaysHabits {
            if let at = habit.recurrence.time(on: day) { items.append(.habit(habit, at: at)) }
        }
        items.sort { $0.start < $1.start }
        let anyTimeHabits = todaysHabits.filter { $0.recurrence.time(on: day) == nil }
            .sorted { ($0.recurrence.placementHour ?? 99) < ($1.recurrence.placementHour ?? 99) }

        let earlier: [RiverItem] = isToday ? items.filter { $0.end <= now } : (day < today ? items : [])
        let later: [RiverItem] = isToday ? items.filter { $0.end > now } : (day > today ? items : [])

        // Untimed tasks are never invisible: today's plus anything captured
        // today without a day sit in "Any time today".
        let capturedToday: (TaskItem) -> Bool = { cal.isDate($0.createdAt, inSameDayAs: now) }
        // Today's first thing sits at the top on its own, so the lists below
        // leave it out (a timed one keeps its place on the river too).
        let firstThing: TaskItem? = isToday
            ? FirstThingStore.activeTask(in: openTasks, enabled: firstThingOn, taskID: firstThingID, forDay: firstThingForDay, now: now)
            : nil
        let pickedID: UUID? = firstThing?.id
        let listed: [TaskItem] = openTasks.filter { $0.id != pickedID }
        let anyTime = listed.filter { task in
            task.scheduledTime == nil && (task.isOn(day: day) || (isToday && task.day == nil && capturedToday(task)))
        }
        .sorted { $0.createdAt > $1.createdAt }
        let slipped = isToday ? listed.filter { task in
            guard let d = task.day else { return false }
            return d < today
        } : []
        let upcoming = isToday ? listed.filter { task in
            guard let d = task.day else { return false }
            return d > today
        } : []
        let someday = isToday ? listed.filter { $0.day == nil && !capturedToday($0) } : []
        // The welcome back card's tasks come from the same open tasks, so a
        // tick on the river takes one off the card too. While it shows, its
        // tasks are not listed again under Any time, and earlier days fold away.
        let cardShowing = appState.showingReturnCard && isToday
        let returnTasks: [TaskItem] = cardShowing ? RankingService().topTasksForReturn(in: listed, now: now) : []
        let anyTimeLists = TodayLogic.anyTimeSections(slipped: slipped, anyTime: anyTime, id: { $0.id },
                                                      returnCardIDs: returnTasks.map(\.id), cardShowing: cardShowing)
        let doneThatDay = doneTasks.filter { task in
            guard let at = task.completedAt else { return false }
            return cal.isDate(at, inSameDayAs: day)
        }
        let calendarEvents = (macCalendar.events(on: day) + composio.cachedEvents(on: day)).sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
        let nothing = items.isEmpty && anyTime.isEmpty && anyTimeHabits.isEmpty && doneThatDay.isEmpty && calendarEvents.isEmpty
        // Gaps are breathing room: one quiet line about the current or next free stretch.
        let riverSpans: [TimelineMath.Span] = items.map { TimelineMath.Span(start: $0.start, end: $0.end) }
        let eventSpans: [TimelineMath.Span] = calendarEvents.filter { !$0.isAllDay }.map { TimelineMath.Span(start: $0.start, end: $0.end) }
        let blockSpans = riverSpans + eventSpans
        let freeLine: String? = isToday ? freeGapLine(blocks: blockSpans, today: today, now: now, calendar: cal) : nil
        // Below the river: ended events leave on today (all-day ones stay), three at most before "and N more".
        let eventTimes = calendarEvents.map { TodayLogic.EventTime(start: $0.start, end: $0.end, isAllDay: $0.isAllDay) }
        let eventLists = TodayLogic.listedEvents(eventTimes, now: now, isToday: isToday)
        let shownEvents = eventLists.shown.map { calendarEvents[$0] }
        let moreEvents = eventLists.more.map { calendarEvents[$0] }
        let noTimedEvents = TodayLogic.noTimedEventsListed(eventTimes, now: now, isToday: isToday)
        // What the scroll rules need to know about this page.
        let firstThingShowing = firstThing != nil
        let hasEarlierBlocks = !earlier.isEmpty

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    if cardShowing {
                        ReturnCardView(topTasks: returnTasks, onDismiss: {
                            withAnimation(DesignTokens.Animation.gentle) { appState.showingReturnCard = false }
                        })
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    header(now: now, day: day, isToday: isToday)

                    if let firstThing {
                        FirstThingCard(task: firstThing)
                            .transition(.opacity)
                    }

                    if !anyTimeHabits.isEmpty {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            SectionHeader(title: isToday ? Copy.habitsToday : Copy.habitsTitle, subtitle: Copy.timelineHabitsHint)
                            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                                ForEach(anyTimeHabits) { habit in
                                    HabitPebble(habit: habit, day: day)
                                }
                            }
                        }
                    }

                    // The river
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        ForEach(earlier) { item in riverRow(item, day: day, now: now) }
                        if isToday {
                            NowLineView(now: now)
                                .id(Self.nowLineID)
                            if let line = freeLine {
                                Text(line)
                                    .font(DesignTokens.Typography.caption)
                                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                                    .padding(.leading, 74)
                            }
                        }
                        // Only when the calendar lists nothing with a time either.
                        if items.isEmpty && isToday && noTimedEvents {
                            Text(Copy.timelineNoTimed)
                                .font(DesignTokens.Typography.callout)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                .padding(.leading, 74)
                                .padding(.vertical, DesignTokens.Spacing.sm)
                        }
                        ForEach(later) { item in riverRow(item, day: day, now: now) }
                    }

                    if !shownEvents.isEmpty {
                        MacCalendarSection(events: shownEvents, more: moreEvents, moreOpen: $moreEventsOpen, now: now, isToday: isToday)
                    }

                    if !isToday && nothing {
                        CalmEmptyState(icon: "leaf", title: Copy.timelineDayEmpty)
                    }

                    if !anyTimeLists.open.isEmpty {
                        pebbleSection(title: isToday ? Copy.timelineAnyTime : Copy.calendarAnyTime,
                                      subtitle: slipped.isEmpty || cardShowing ? nil : Copy.timelineSlippedNote,
                                      tasks: anyTimeLists.open)
                    }
                    if !anyTimeLists.earlierDays.isEmpty {
                        // A plain title and no count; they are all still in List.
                        DisclosureGroup(isExpanded: $earlierDaysOpen) {
                            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                                ForEach(anyTimeLists.earlierDays) { task in
                                    TaskPebble(task: task)
                                }
                            }
                            .padding(.top, DesignTokens.Spacing.sm)
                        } label: {
                            SectionHeader(title: Copy.listEarlier)
                        }
                    }
                    if !upcoming.isEmpty {
                        upcomingSection(upcoming)
                    }
                    if !someday.isEmpty {
                        pebbleSection(title: Copy.timelineSomeday, subtitle: nil, tasks: someday)
                    }
                    if !doneThatDay.isEmpty {
                        doneSection(doneThatDay, title: isToday ? Copy.timelineDoneToday : Copy.timelineDoneThatDay)
                    }
                }
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(Self.topID)
            }
            // Rules in TodayLogic.scrollTarget: straight to Now on open when
            // earlier blocks push it down, gently after Back to today (none with
            // Reduce Motion), never on a day arrow. A welcome back card that
            // appears is scrolled into view; Continue goes back to Now.
            .onAppear {
                scroll(proxy, .opened, firstThingShowing: firstThingShowing, hasEarlierBlocks: hasEarlierBlocks, animated: false)
            }
            .onChange(of: appState.viewingDay) { _, _ in
                let trigger: TodayLogic.ScrollTrigger = scrollAfterDayChange ? .backToToday : .dayArrow
                scrollAfterDayChange = false
                scroll(proxy, trigger, firstThingShowing: firstThingShowing, hasEarlierBlocks: hasEarlierBlocks, animated: true)
            }
            .onChange(of: appState.showingReturnCard) { _, showing in
                scroll(proxy, showing ? .cardShown : .cardClosed,
                       firstThingShowing: firstThingShowing, hasEarlierBlocks: hasEarlierBlocks, animated: true)
            }
        }
    }

    private var viewingToday: Bool {
        appState.viewingDay.map { Calendar.current.isDateInToday($0) } ?? true
    }

    /// Scrolls where TodayLogic.scrollTarget says, after this layout pass so
    /// the Now line or the card is there to scroll to. The card is checked
    /// again then, so a card that arrived meanwhile is not pushed off screen.
    private func scroll(_ proxy: ScrollViewProxy, _ trigger: TodayLogic.ScrollTrigger,
                        firstThingShowing: Bool, hasEarlierBlocks: Bool, animated: Bool) {
        DispatchQueue.main.async {
            let target = TodayLogic.scrollTarget(trigger, viewingToday: viewingToday,
                                                 cardShowing: appState.showingReturnCard,
                                                 firstThingShowing: firstThingShowing,
                                                 hasEarlierBlocks: hasEarlierBlocks)
            let move: () -> Void
            switch target {
            case .stay:
                return
            case .top:
                move = { proxy.scrollTo(Self.topID, anchor: .top) }
            case .now:
                move = { proxy.scrollTo(Self.nowLineID, anchor: UnitPoint(x: 0.5, y: CGFloat(TodayLogic.nowLineAnchorY))) }
            }
            if animated && !reduceMotion {
                withAnimation(DesignTokens.Animation.gentle) { move() }
            } else {
                move()
            }
        }
    }

    /// "Free until 3:30 PM" while nothing is on now and something comes later,
    /// or the next free stretch while a block is on. Nil when there is nothing
    /// worth saying (no timed blocks, or the rest of the day is already free).
    private func freeGapLine(blocks: [TimelineMath.Span], today: Date, now: Date, calendar: Calendar) -> String? {
        guard !blocks.isEmpty else { return nil }
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
        let gaps = TimelineMath.freeGaps(blocks: blocks, dayStart: today, dayEnd: dayEnd, now: now, minMinutes: 15)
        guard let gap = gaps.first else { return nil }
        let runsToDayEnd = gap.end >= dayEnd
        if gap.start <= now {
            return runsToDayEnd ? nil : String(format: Copy.timelineFreeUntil, Format.time(gap.end))
        }
        if runsToDayEnd {
            return String(format: Copy.timelineFreeFrom, Format.time(gap.start))
        }
        return String(format: Copy.timelineFreeFromTo, Format.time(gap.start), Format.time(gap.end))
    }

    @ViewBuilder
    private func riverRow(_ item: RiverItem, day: Date, now: Date) -> some View {
        switch item {
        case .task(let task, let overlaps):
            TimelineTaskRow(task: task, now: now, overlapsPrevious: overlaps)
        case .habit(let habit, let at):
            HabitRiverRow(habit: habit, day: day, time: at, now: now)
        }
    }

    private func header(now: Date, day: Date, isToday: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isToday ? Copy.timelineTitle : Format.day(day))
                    .font(DesignTokens.Typography.hero)
                Text(Format.longDay(day))
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            HStack(spacing: 2) {
                Button { step(day, by: -1) } label: { Image(systemName: "chevron.left") }
                    .help(Copy.calendarPrev)
                    .accessibilityLabel(Copy.a11yPreviousDay)
                Button { step(day, by: 1) } label: { Image(systemName: "chevron.right") }
                    .help(Copy.calendarNext)
                    .accessibilityLabel(Copy.a11yNextDay)
            }
            .buttonStyle(.borderless)
            if !isToday {
                Button(Copy.timelineBackToToday) {
                    scrollAfterDayChange = true
                    withAnimation(DesignTokens.Animation.gentle) { appState.viewingDay = nil }
                }
                .buttonStyle(SoftButtonStyle())
            }
            Button {
                AppDelegate.shared?.showCapturePanel()
            } label: {
                Label(Copy.menuBarQuickCapture, systemImage: "plus")
            }
            .buttonStyle(SoftButtonStyle())
            .help(String(format: Copy.captureHotkeyHintFormat, HotkeyShortcut.current.display))
        }
    }

    private func step(_ day: Date, by days: Int) {
        let next = Calendar.current.date(byAdding: .day, value: days, to: day) ?? day
        withAnimation(DesignTokens.Animation.gentle) {
            appState.viewingDay = Calendar.current.isDateInToday(next) ? nil : next
        }
    }

    private func pebbleSection(title: String, subtitle: String?, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: title, subtitle: subtitle)
            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                ForEach(tasks) { task in
                    TaskPebble(task: task)
                }
            }
        }
    }

    private func upcomingSection(_ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.timelineUpcoming)
            ForEach(tasks.prefix(6)) { task in
                HStack {
                    Circle().fill(DesignTokens.Colors.folder(task.inferredFolder)).frame(width: 6, height: 6)
                    Text(task.title)
                        .font(DesignTokens.Typography.callout)
                    Spacer()
                    Text(Format.when(day: task.scheduledDate, time: task.scheduledTime) ?? "")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .taskContextMenu(task)
            }
            if tasks.count > 6 {
                Text(String(format: Copy.timelineMoreLater, tasks.count - 6))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
        }
        .glassCard()
    }

    private func doneSection(_ tasks: [TaskItem], title: String) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: title)
            ForEach(tasks) { task in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(DesignTokens.Colors.success)
                        .accessibilityHidden(true)
                    Text(task.title)
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Spacer()
                    Button(Copy.taskUndo) {
                        task.reopen()
                        try? modelContext.save()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
        }
    }
}

// MARK: - Row

struct TimelineTaskRow: View {
    let task: TaskItem
    let now: Date
    /// Starts before the block above ends: nudged in, with a quiet note.
    var overlapsPrevious: Bool = false
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    /// Where this block stands against now (pure rules in TimelineMath).
    private var progress: TimelineMath.Progress? {
        guard let start = task.scheduledTime else { return nil }
        return TimelineMath.progress(start: start, duration: task.duration, now: now)
    }
    private var isPast: Bool { progress.map { $0.phase == .past } ?? true }
    private var isNow: Bool { progress?.phase == .current }
    /// The folder the colour bar stands for: one in his folder list. Nil for
    /// Inbox, or a folder no longer listed (the bar shows Inbox's colour then).
    private var barFolder: String? {
        guard let folder = task.inferredFolder, FolderSeed.named(folder) != nil else { return nil }
        return folder
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            VStack(alignment: .trailing, spacing: 2) {
                if let start = task.scheduledTime {
                    Text(Format.time(start))
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(isPast ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                    if task.durationWasStated {
                        Text(Format.minutes(task.duration))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                }
            }
            .frame(width: 58, alignment: .trailing)

            // Block height grows gently with duration: time you can see.
            // Its colour is the folder's, named on hover and to VoiceOver.
            RoundedRectangle(cornerRadius: 2)
                .fill(DesignTokens.Colors.folder(task.inferredFolder).opacity(isPast ? 0.35 : 0.9))
                .frame(width: 4, height: task.durationWasStated ? max(36, min(140, CGFloat(task.duration / 60) * 1.4)) : 36)
                .help(barFolder ?? "")
                .accessibilityElement()
                .accessibilityLabel(barFolder ?? "")
                .accessibilityHidden(barFolder == nil)

            VStack(alignment: .leading, spacing: 6) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(isPast ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                    .accessibilityValue(isNow ? Copy.a11yHappeningNow : (isPast ? Copy.a11yEarlier : ""))
                // A stated length is already beside the time, so no guess here.
                if let caption = task.captionLine(showingGuess: !task.durationWasStated) {
                    Text(caption)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(2)
                }
                HStack(spacing: 6) {
                    // The colour bar already shows a folder he has; the chip
                    // stays only for one the bar can't show (no longer listed).
                    if let folder = task.inferredFolder, barFolder == nil {
                        ChipView(text: folder, icon: DesignTokens.Colors.folderIcon(folder), color: DesignTokens.Colors.folder(folder))
                    }
                    ForEach(task.people) { person in
                        ChipView(text: person.name, icon: "person.fill", color: DesignTokens.Colors.friends)
                    }
                    if isNow, let end = task.endTime {
                        // Digits stay, but quiet: the bar below carries it,
                        // and speaks it, so VoiceOver hears it once.
                        Text(String(format: Copy.menuBarLeft, Format.minutes(end.timeIntervalSince(now))))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .accessibilityHidden(true)
                    } else if !isPast, let start = task.scheduledTime {
                        Text(Format.relative(to: start, now: now))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                }
                if isNow, let current = progress, let end = task.endTime {
                    TimelineDrainingBar(fractionLeft: current.fractionLeft,
                                        valueText: String(format: Copy.menuBarLeft, Format.spokenMinutes(end.timeIntervalSince(now))))
                }
                if overlapsPrevious {
                    Label(Copy.timelineSameTime, systemImage: "square.on.square")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
                if task.returnCount > 0 {
                    Text(String(format: Copy.taskReturns, task.returnCount))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.success)
                }
            }
            Spacer()
            Button {
                complete()
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(Copy.taskComplete)
            .accessibilityLabel(Copy.taskComplete)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous)
                .fill(isNow ? DesignTokens.Colors.accent.opacity(0.10) : Color.primary.opacity(isPast ? 0.02 : 0.04))
        )
        .opacity(isPast ? 0.75 : 1)
        .padding(.leading, overlapsPrevious ? 18 : 0)
        .taskContextMenu(task)
    }

    private func complete() {
        Self.complete(task, context: modelContext, companion: companion)
    }

    /// One tick, wherever it is pressed (river row, welcome back card):
    /// `complete()` learns the time taken and counts it in the tally once,
    /// the first thing pick is forgotten if it was this task, then reminders
    /// are cancelled and the pet reacts.
    static func complete(_ task: TaskItem, context: ModelContext, companion: CompanionService) {
        withAnimation(DesignTokens.Animation.gentle) {
            task.complete()
        }
        FirstThingStore.clearIfPicked(task)
        NotificationService.shared.cancelReminders(for: task)
        try? context.save()
        companion.reactToTaskCompletion(task)
    }
}

// MARK: - Draining bar

/// Time left in the current block as a thin bar that shrinks, so the time
/// can be seen without reading digits. Soft accent, never red. No animation
/// when Reduce Motion is on.
struct TimelineDrainingBar: View {
    /// 1 at the start of the block, 0 at its end.
    let fractionLeft: Double
    /// Spoken value, like "25m left".
    let valueText: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = CGFloat(min(1, max(0, fractionLeft)))
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(DesignTokens.Colors.accent.opacity(0.12))
                Capsule()
                    .fill(DesignTokens.Colors.accentLight.opacity(0.85))
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(maxWidth: 240)
        .frame(height: 4)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: fraction)
        .accessibilityElement()
        .accessibilityLabel(Copy.timelineTimeLeftLabel)
        .accessibilityValue(valueText)
    }
}

// MARK: - Now line

struct NowLineView: View {
    let now: Date

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text(Format.time(now))
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.accent)
                .frame(width: 58, alignment: .trailing)
            Circle()
                .fill(DesignTokens.Colors.accent)
                .frame(width: 10, height: 10)
                .shadow(color: DesignTokens.Colors.accent.opacity(0.5), radius: 4)
            Text(Copy.timelineNowLine)
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.accent)
            Rectangle()
                .fill(DesignTokens.Colors.accentGradient)
                .frame(height: 2)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Copy.timelineNowLine) \(Format.time(now))")
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Pebble (untimed task)

struct TaskPebble: View {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Circle()
                .fill(DesignTokens.Colors.folder(task.inferredFolder))
                .frame(width: 7, height: 7)
            Text(task.title)
                .font(DesignTokens.Typography.callout)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(1)
            Button {
                TimelineTaskRow.complete(task, context: modelContext, companion: companion)
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(Copy.taskComplete)
            .accessibilityLabel(Copy.taskComplete)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(DesignTokens.Colors.hairline))
        .help([task.rawInput.isEmpty ? task.title : String(format: Copy.taskYouSaid, task.rawInput), task.methodsCaption]
            .compactMap { $0 }.joined(separator: "\n"))
        .taskContextMenu(task)
    }
}

// MARK: - Shared context menu

private struct TaskContextMenu: ViewModifier {
    let task: TaskItem
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @ObservedObject private var composio = ComposioCalendarService.shared
    @State private var addingToCalendar = false
    @State private var method: TaskMethodSheet?

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(Copy.taskStartFocus) { appState.startFocus(on: task) }
            // Helpful methods: each opens only when he picks it.
            Menu(Copy.settingsMethods) {
                Button(Copy.implementationIntentionMenu) { method = .intention }
                Button(Copy.taskStuck) { method = .tinyStep }
                Button(Copy.taskThoughtCheck) { method = .thoughtCheck }
                Button(Copy.taskEstimate) { method = .estimate }
                Button(Copy.taskFocusTimer) { method = .pomodoro }
            }
            // Only when he turned on Google Calendar (Composio) in Settings.
            if composio.isEnabled {
                Button(Copy.taskAddToGoogleCalendar) { addingToCalendar = true }
            }
            // Moving it teaches the folder guess for next time (FolderLearning).
            Menu(Copy.folderLearningMoveTo) {
                ForEach(FolderCatalog.current, id: \.name) { folder in
                    Button(folder.name) { moveTo(folder: folder.name) }
                        .disabled(folder.name.caseInsensitiveCompare(task.inferredFolder ?? FolderSeed.inboxName) == .orderedSame)
                }
            }
            Button(task.markedAsHard ? Copy.taskUnmarkHard : Copy.taskMarkHard) {
                task.markedAsHard.toggle()
                save()
            }
            Button(Copy.taskThisEvening) {
                task.moveToThisEvening()
                NotificationService.shared.scheduleReminders(for: task)
                save()
            }
            Button(Copy.taskMoveToTomorrow) {
                task.moveToTomorrow()
                NotificationService.shared.scheduleReminders(for: task)
                save()
            }
            Button(Copy.taskRest) {
                task.isResting = true
                NotificationService.shared.cancelReminders(for: task)
                save()
            }
            Divider()
            Button(Copy.taskDelete) {
                NotificationService.shared.cancelReminders(for: task)
                modelContext.delete(task)
                save()
            }
        }
        .sheet(isPresented: $addingToCalendar) {
            AddTaskToCalendarSheet(task: task)
        }
        .sheet(item: $method, onDismiss: save) { which in
            TaskMethodSheetView(which: which, task: task)
        }
    }

    private func save() { try? modelContext.save() }

    /// Puts the task in another folder (Inbox = nil) and lets its words vote
    /// for that folder. Marked as his edit, so a late model refine leaves it.
    private func moveTo(folder name: String) {
        let chosen: String? = name.caseInsensitiveCompare(FolderSeed.inboxName) == .orderedSame ? nil : name
        let current = task.inferredFolder
        guard (chosen ?? FolderSeed.inboxName).caseInsensitiveCompare(current ?? FolderSeed.inboxName) != .orderedSame else { return }
        FolderLearning.learn(title: task.title, chosen: chosen, guessed: current, folders: FolderCatalog.current)
        task.inferredFolder = chosen
        task.userEditedFields = true
        save()
    }
}

enum TaskMethodSheet: String, Identifiable {
    case intention, tinyStep, thoughtCheck, estimate, pomodoro
    var id: String { rawValue }
}

/// The method sheets for one task, shared by the context menu and debug previews.
struct TaskMethodSheetView: View {
    let which: TaskMethodSheet
    let task: TaskItem

    var body: some View {
        switch which {
        case .intention: ImplementationIntentionSheet(task: task)
        case .tinyStep: TinyStepView(task: task)
        case .thoughtCheck: ThoughtCheckView(task: task)
        case .estimate: EstimateEntryView(task: task)
        case .pomodoro: PomodoroView(task: task)
        }
    }
}

extension View {
    func taskContextMenu(_ task: TaskItem) -> some View {
        modifier(TaskContextMenu(task: task))
    }
}


// MARK: - Mac Calendar (read only)

/// His calendar events for the day (Mac Calendar, and Google events when he
/// turned those on). Read only: no check, no edit, no delete. Sits below the
/// river; on today ended events are left out (TodayLogic.listedEvents) and
/// past the first three the rest fold under "and N more".
struct MacCalendarSection: View {
    let events: [MacCalendarService.Event]
    var more: [MacCalendarService.Event] = []
    @Binding var moreOpen: Bool
    let now: Date
    let isToday: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: Copy.macCalendarSection)
            VStack(spacing: 2) {
                ForEach(events) { event in row(event) }
                if !more.isEmpty {
                    DisclosureGroup(isExpanded: $moreOpen) {
                        VStack(spacing: 2) {
                            ForEach(more) { event in row(event) }
                        }
                    } label: {
                        Text(String(format: Copy.macCalendarMore, more.count))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                }
            }
            .glassCard(radius: DesignTokens.CornerRadius.md, padding: 6)
        }
    }

    private func row(_ event: MacCalendarService.Event) -> some View {
        let past = isToday && event.end <= now
        let current = isToday && event.start <= now && now < event.end
        return HStack(spacing: 10) {
            Text(event.isAllDay ? Copy.macCalendarAllDay : Format.time(event.start))
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(current ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                .frame(width: 58, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2)
                .fill(event.color)
                .frame(width: 4, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(DesignTokens.Typography.callout)
                    .lineLimit(1)
                    .accessibilityValue(current ? Copy.a11yHappeningNow : (past ? Copy.a11yEarlier : ""))
                if !event.isAllDay {
                    Text(String(format: Copy.macCalendarRange, Format.time(event.start), Format.time(event.end), event.calendarName))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(1)
                } else {
                    Text(event.calendarName)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(current ? DesignTokens.Colors.accent.opacity(0.08) : Color.clear)
        )
        .opacity(past ? 0.6 : 1)
    }
}
