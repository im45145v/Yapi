import SwiftUI
import SwiftData

/// What sits in the menu bar itself: an icon plus the next anchor, short.
struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow

    // Icon only. A Label with the word "Yapi" plus @Query was a known first-run
    // risk, and on a full menu bar the text gets pushed into the hidden extras.
    // Current / next still shows inside the menu bar window.
    var body: some View {
        Image(systemName: "circle.hexagongrid")
            .symbolRenderingMode(.hierarchical)
            .help(Copy.appName)
            .accessibilityLabel(Copy.appName)
            .onReceive(NotificationCenter.default.publisher(for: .yapiOpenMain)) { note in
                AppDelegate.shared?.noteMainWindowRequested()
                if let section = note.object as? MainSection {
                    AppState.shared.selectedSection = section
                }
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
    }
}

/// The compact menu bar window (about 260 pt wide): now/next in one line
/// each, speak or type a task, and small doors into the main window.
struct MenuBarContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService
    @AppStorage(CompanionService.enabledKey) private var showPet = true
    @AppStorage(GetReadyLogic.enabledKey) private var getReadyOn = false
    @AppStorage(GetReadyLogic.minutesKey) private var getReadyMinutes = GetReadyLogic.defaultMinutes
    // Tomorrow's first thing (off by default, see FirstThingLogic).
    @AppStorage(FirstThingLogic.enabledKey) private var firstThingOn = false
    @AppStorage(FirstThingLogic.eveningHourKey) private var firstThingHour = FirstThingLogic.defaultEveningHour
    @AppStorage(FirstThingLogic.taskIDKey) private var firstThingID = ""
    @AppStorage(FirstThingLogic.forDayKey) private var firstThingForDay = ""
    @AppStorage(FirstThingLogic.dismissedKey) private var firstThingDismissed = ""
    // The capture shortcut that is registered now (after a fallback it can
    // differ from the saved one; nil when none could be registered).
    // Refreshed on appear and on every change.
    @State private var hotkeyDisplay: String? = HotkeyShortcut.default.display

    private static var registeredHotkey: HotkeyShortcut? {
        guard let delegate = AppDelegate.shared else { return HotkeyShortcut.current }
        return delegate.workingHotkey
    }

    @Query(filter: #Predicate<TaskItem> { !$0.completed && !$0.isResting },
           sort: \TaskItem.scheduledTime)
    private var openTasks: [TaskItem]

    @Query(sort: \CaptureRecord.createdAt, order: .reverse)
    private var captures: [CaptureRecord]

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @ObservedObject private var recent = RecentCapture.shared

    @State private var hoveredAnchor: UUID?
    @State private var justDone: String?
    @State private var hoveringFocus = false
    @State private var showMore = false
    // The menu bar window and the last counted visit. A class, so updating
    // them never redraws the view.
    @State private var menuWindow = MenuWindowBox()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        .padding(10)
        .frame(width: 260)
        // Which window this view sits in, so only that window becoming key
        // counts below. Reads only; never opens or shows a window.
        .background(HostWindowReader { menuWindow.window = $0 })
        // Opening the menu bar window is a visit. onAppear covers the first
        // open; the menu bar window can stay alive between opens, so its
        // becoming key covers every later one (see MenuBarVisit).
        .onAppear { noteVisit() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            guard let window = note.object as? NSWindow, let mine = menuWindow.window, window === mine else { return }
            noteVisit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .yapiHotkeyChanged)) { _ in
            hotkeyDisplay = Self.registeredHotkey?.display
        }
    }

    /// A visit: checks the gap (welcome back) before recording it, and after
    /// a nap the pet wakes and says hello once. onAppear and the window
    /// becoming key on the same open count once. Never opens the main window.
    private func noteVisit(now: Date = Date()) {
        hotkeyDisplay = Self.registeredHotkey?.display
        guard MenuBarVisit.isNewOpen(lastCounted: menuWindow.lastVisit, now: now) else { return }
        menuWindow.lastVisit = now
        appState.noteEngagement(now: now)
        companion.noteVisit(now: now)
        FirstThingStore.clearIfStale(context: modelContext, now: now)
    }

    /// First untimed task for today (or captured today), so the menu still
    /// offers one small thing when nothing is timed.
    private func anyTimeTask(now: Date, excluding skipID: UUID? = nil) -> TaskItem? {
        let cal = Calendar.current
        return openTasks
            .filter { $0.id != skipID }
            .filter { $0.scheduledTime == nil && ($0.isOn(day: now) || ($0.day == nil && cal.isDate($0.createdAt, inSameDayAs: now))) }
            .sorted { $0.createdAt > $1.createdAt }
            .first
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let ranking = RankingService()
        let current = ranking.currentTask(in: openTasks, now: now)
        let next = ranking.nextTask(in: openTasks, now: now)
        let focusing = appState.activeFocusSession
        // Picked last evening. MenuBarLines decides where it shows, never twice.
        let first = FirstThingStore.activeTask(in: openTasks, enabled: firstThingOn, taskID: firstThingID, forDay: firstThingForDay, now: now)
        let firstStep: String? = first.flatMap { FirstThingStore.tinyStep(of: $0) }
        let loose = anyTimeTask(now: now, excluding: first?.id)
        // The evening row waits while a focus session runs.
        let eveningSuggestions: [TaskItem] = focusing == nil && FirstThingLogic.shouldShowEveningRow(
            enabled: firstThingOn, eveningHour: firstThingHour, pickedForDay: firstThingForDay,
            dismissedEvening: firstThingDismissed, now: now, calendar: .current)
            ? ranking.firstThingSuggestions(in: openTasks, for: FirstThingLogic.pickDay(now: now, calendar: .current))
            : []
        let ready = getReadyAnchor(now: now)
        // At most three lines, a task named once (see MenuBarLines).
        let lines = MenuBarLines.pick(MenuBarLines.Input(
            focusRunning: focusing != nil,
            focusTaskID: focusing?.task?.id,
            nowID: current?.id,
            firstThingID: first?.id,
            firstThingHasTinyStep: firstStep != nil,
            anyTimeID: loose?.id,
            nextID: next?.id,
            nextStart: next?.scheduledTime,
            getReadyTarget: ready?.target,
            eveningRowShowing: !eveningSuggestions.isEmpty))

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if appState.showingReturnCard {
                    // After a gap the greeting takes the date's place. The
                    // three things wait in Today, one click on the Today door.
                    Label(Copy.returnTitle, systemImage: "sun.max")
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(DesignTokens.Colors.accent)
                        .lineLimit(1)
                        .help(Copy.menuBarWelcomeBack)
                } else {
                    Text(Format.longDay(now))
                        .font(DesignTokens.Typography.captionBold)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer()
                let todayCount = captures.prefix(200).filter { Calendar.current.isDate($0.createdAt, inSameDayAs: now) }.reduce(0) { $0 + $1.taskCount }
                if todayCount > 0 {
                    Text(String(format: Copy.menuBarCapturedToday, todayCount))
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
                if showPet {
                    PetFace(mood: companion.currentMood, size: 14)
                        .accessibilityElement(children: .ignore)
                        .help(companion.currentMessage)
                        .accessibilityLabel(companion.currentMessage)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.self) { kind in
                    switch kind {
                    case .focus:
                        if let focusing { focusLine(focusing) }
                    case .now:
                        if let current {
                            anchorLine(label: Copy.menuBarNowLabel, task: current, now: now, isNow: true)
                        }
                    case .firstThing(let withStep, let isNow):
                        if let first {
                            anchorLine(label: Copy.firstThingLabel, task: first, now: now, isNow: isNow,
                                       step: withStep ? firstStep : nil)
                        }
                    case .anyTime:
                        if let loose {
                            anchorLine(label: Copy.menuBarAnyTimeLabel, task: loose, now: now, isNow: false)
                        }
                    case .getReady:
                        if let ready { getReadyLine(ready) }
                    case .next:
                        if let next {
                            anchorLine(label: Copy.menuBarNextLabel, task: next, now: now, isNow: false)
                        }
                    }
                }
                if let justDone {
                    Label(justDone, systemImage: "checkmark.circle.fill")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.success)
                        .transition(.opacity)
                }
                if lines.isEmpty && justDone == nil {
                    Text(Copy.menuBarNoTasks)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if !eveningSuggestions.isEmpty {
                // Below the card and folded to its title: one click shows the choices.
                FirstThingEveningRow(suggestions: eveningSuggestions, onPick: { task in
                    pickFirstThing(task)
                }, onNotNow: {
                    withAnimation(DesignTokens.Animation.gentle) {
                        firstThingDismissed = FirstThingLogic.eveningString(now: Date(), calendar: .current)
                    }
                })
                .transition(.opacity)
            }

            habitLine(now: now)

            if recent.isFresh(now: now), let entry = recent.entry {
                MenuRow(title: Copy.menuBarUndoLast, icon: "arrow.uturn.backward") {
                    recent.undo(context: modelContext)
                }
                .help(entry.summary.isEmpty ? Copy.menuBarUndoLastHelp : entry.summary)
            }

            VStack(spacing: 0) {
                MenuRow(title: Copy.menuBarSpeak, icon: "waveform", shortcut: hotkeyDisplay) {
                    capture(listening: true)
                }
                MenuRow(title: Copy.menuBarType, icon: "keyboard") {
                    capture(listening: false)
                }
            }

            HStack(spacing: 4) {
                SectionDoor(title: Copy.menuBarToday, icon: "sun.horizon") {
                    appState.viewingDay = nil
                    open(.today)
                }
                SectionDoor(title: Copy.menuBarList, icon: "list.bullet") { open(.list) }
                SectionDoor(title: Copy.sectionCalendar, icon: "calendar") { open(.calendar) }
                SectionDoor(title: Copy.menuBarHabits, icon: "repeat") { open(.habits) }
                SectionDoor(title: Copy.menuBarMore, icon: "ellipsis.circle") {
                    withAnimation(DesignTokens.Animation.gentle) { showMore.toggle() }
                }
            }

            if showMore {
                HStack(spacing: 4) {
                    SectionDoor(title: Copy.menuBarFocus, icon: "timer") {
                        appState.startFocus(on: current ?? first ?? next)
                        open(.focus)
                    }
                    SectionDoor(title: Copy.menuBarJournal, icon: "book") { open(.journal) }
                    SectionDoor(title: Copy.menuBarPatterns, icon: "chart.bar") { open(.patterns) }
                    SectionDoor(title: Copy.menuBarWeek, icon: "calendar.badge.checkmark") {
                        appState.showingWeeklyReview = true
                        open(.patterns)
                    }
                }
                .transition(.opacity)
            }

            Divider()

            HStack {
                SettingsLink {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                .help(Copy.menuBarSettings)
                .accessibilityLabel(Copy.menuBarSettings)
                Spacer()
                Button { NSApplication.shared.terminate(nil) } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.plain)
                .help(Copy.menuBarQuit)
                .accessibilityLabel(Copy.menuBarQuit)
            }
            .font(.system(size: 12))
            .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    /// One line: dot · Now/Next · title · time left / starts in. A first
    /// thing on line 1 carries its tiny step just below, in the same element.
    private func anchorLine(label: String, task: TaskItem, now: Date, isNow: Bool, step: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(DesignTokens.Colors.folder(task.inferredFolder))
                        .frame(width: 6, height: 6)
                    Text(label)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                    Text(task.title)
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    if hoveredAnchor == task.id {
                        anchorActions(task)
                    } else if let start = task.scheduledTime {
                        Text(isNow ? String(format: Copy.menuBarLeft, Format.minutes((task.endTime ?? start).timeIntervalSince(now)))
                                   : Format.relative(to: start, now: now))
                            .accessibilityLabel(isNow ? String(format: Copy.menuBarLeft, Format.spokenMinutes((task.endTime ?? start).timeIntervalSince(now)))
                                                      : Format.relative(to: start, now: now))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(height: 18)
                .contentShape(Rectangle())
                .onHover { inside in hoveredAnchor = inside ? task.id : (hoveredAnchor == task.id ? nil : hoveredAnchor) }
                .help(task.rawInput.isEmpty ? task.title : String(format: Copy.taskYouSaid, task.rawInput))
                if let step {
                    Text(Copy.taskTinyStep + ": " + step)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.leading, 12)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityActions {
                // Same as the hover timer button: only while nothing runs.
                if appState.activeFocusSession == nil {
                    Button(Copy.menuBarFocusTen) { focusTen(on: task) }
                }
            }
            .accessibilityAction(named: Copy.menuBarDone) { complete(task) }
            .accessibilityAction(named: Copy.menuBarSnooze15) { snooze(task) { $0.snooze(minutes: 15) } }
            .accessibilityAction(named: Copy.menuBarSnoozeTomorrow) {
                FirstThingStore.clearIfActive(task)
                snooze(task) { $0.moveToTomorrow() }
            }
            if isNow, let start = task.scheduledTime, let end = task.endTime {
                // Time made visible: how much of this block is left.
                let total = max(end.timeIntervalSince(start), 1)
                let left = max(0, min(1, end.timeIntervalSince(now) / total))
                ProgressView(value: left)
                    .progressViewStyle(.linear)
                    .controlSize(.mini)
                    .tint(DesignTokens.Colors.accent)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Copy.a11yTimeLeft)
                    .accessibilityValue(Format.spokenMinutes(end.timeIntervalSince(now)))
            }
        }
    }

    // MARK: - Get ready

    /// The next timed Mac Calendar event today, when he turned the line on.
    /// Reads only what the Mac Calendar setting already allows; never asks
    /// for access and never opens anything.
    private func getReadyAnchor(now: Date) -> GetReadyLogic.Anchor? {
        guard getReadyOn else { return nil }
        let events = MacCalendarService.shared.events(on: now).map {
            GetReadyLogic.Event(title: $0.title, start: $0.start, end: $0.end, isAllDay: $0.isAllDay)
        }
        return GetReadyLogic.anchor(now: now, events: events, getReadyMinutes: getReadyMinutes)
    }

    /// One quiet line: "Get ready for Dentist in 25m", then "Dentist starts in 6m".
    private func getReadyLine(_ anchor: GetReadyLogic.Anchor) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
            Text(GetReadyLogic.line(for: anchor))
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .frame(height: 18)
        .help(String(format: Copy.getReadyLineHelp, Format.time(anchor.event.start)))
    }

    /// Done, 10 minutes on it, and Later, right in the menu bar. No need to open Today.
    private func anchorActions(_ task: TaskItem) -> some View {
        HStack(spacing: 2) {
            if appState.activeFocusSession == nil {
                Button { focusTen(on: task) } label: {
                    Image(systemName: "timer")
                        .foregroundStyle(DesignTokens.Colors.accent)
                        .frame(width: 20, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Copy.menuBarFocusTen)
                .accessibilityLabel(Copy.menuBarFocusTen)
            }

            Button { complete(task) } label: {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(DesignTokens.Colors.success)
                    .frame(width: 20, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Copy.menuBarDone)
            .accessibilityLabel(Copy.menuBarDone)

            Menu {
                Button(Copy.menuBarSnooze15) { snooze(task) { $0.snooze(minutes: 15) } }
                Button(Copy.menuBarSnooze60) { snooze(task) { $0.snooze(minutes: 60) } }
                Button(Copy.menuBarSnoozeEvening) { snooze(task) { $0.moveToThisEvening() } }
                Button(Copy.menuBarSnoozeTomorrow) {
                    FirstThingStore.clearIfActive(task)
                    snooze(task) { $0.moveToTomorrow() }
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Copy.menuBarSnooze)
            .accessibilityLabel(Copy.menuBarSnooze)
        }
        .font(.system(size: 12))
    }

    /// Stores the pick for tomorrow (or for today, between midnight and 4 AM).
    private func pickFirstThing(_ task: TaskItem) {
        withAnimation(DesignTokens.Animation.gentle) {
            firstThingID = task.id.uuidString
            firstThingForDay = FirstThingLogic.pickDayString(now: Date(), calendar: .current)
        }
    }

    private func complete(_ task: TaskItem) {
        task.complete()
        FirstThingStore.clearIfPicked(task)
        NotificationService.shared.cancelReminders(for: task)
        try? modelContext.save()
        companion.reactToTaskCompletion(task)
        hoveredAnchor = nil
        flash(Copy.menuBarNiceOne)
    }

    /// A short line in the Now/Next card that fades on its own.
    private func flash(_ text: String, seconds: Double = 2.5) {
        withAnimation(DesignTokens.Animation.gentle) { justDone = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            // A newer line keeps its own timer.
            guard justDone == text else { return }
            withAnimation(DesignTokens.Animation.gentle) { justDone = nil }
        }
    }

    // MARK: - Focus

    /// The running focus session on the Now line: what he said he'd do,
    /// minutes left, and a thin bar that drains. Hover offers +5 and End;
    /// VoiceOver offers both as actions. Time up is a quiet line, never an alarm.
    private func focusLine(_ session: FocusSession) -> some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let now = context.date
            let phase = FocusClock.phase(start: session.startTime, planned: session.plannedDuration, now: now)
            let left = FocusClock.fraction(start: session.startTime, planned: session.plannedDuration, now: now)
            let minutes = FocusClock.minutesLeft(start: session.startTime, planned: session.plannedDuration, now: now)
            let intent = session.intent.isEmpty ? Copy.focusNoTask : session.intent
            // Spoken with the same rounding as the "8m left" on screen.
            let spokenLeft = phase == .running ? Format.spokenMinutes(TimeInterval(minutes * 60)) : Copy.menuBarFocusTimeUp
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.accent)
                    Text(Copy.menuBarNowLabel)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                    Text(intent)
                        .font(DesignTokens.Typography.callout)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    if hoveringFocus {
                        focusActions()
                    } else {
                        Text(phase == .running ? String(format: Copy.menuBarFocusLeft, minutes) : Copy.menuBarFocusTimeUp)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(height: 18)
                .contentShape(Rectangle())
                .onHover { hoveringFocus = $0 }
                .help(phase == .running ? Copy.focusEndEarly : Copy.focusTimeUp)
                .accessibilityElement(children: .combine)
                .accessibilityLabel([Copy.menuBarNowLabel, intent,
                                     phase == .running ? String(format: Copy.menuBarLeft, spokenLeft) : spokenLeft]
                    .joined(separator: ", "))
                .accessibilityAction(named: Copy.focusAddFive) {
                    FocusSessions.addTime(context: modelContext, appState: appState)
                }
                .accessibilityAction(named: Copy.focusEnd) { endFocus() }
                ProgressView(value: left)
                    .progressViewStyle(.linear)
                    .controlSize(.mini)
                    .tint(DesignTokens.Colors.accent)
                    .animation(DesignTokens.Animation.gentle, value: left)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Copy.a11yTimeLeft)
                    .accessibilityValue(spokenLeft)
            }
        }
    }

    /// +5 and End, shown while hovering the focus line.
    private func focusActions() -> some View {
        HStack(spacing: 4) {
            Button {
                FocusSessions.addTime(context: modelContext, appState: appState)
            } label: {
                Text(Copy.focusAddFive)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .padding(.horizontal, 5)
                    .frame(height: 18)
                    .background(DesignTokens.Colors.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Copy.focusAddFive)

            Button { endFocus() } label: {
                Image(systemName: "stop.circle")
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .frame(width: 20, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Copy.focusEnd)
            .accessibilityLabel(Copy.focusEnd)
        }
        .font(.system(size: 12))
    }

    /// Same end path as the Focus screen. Shows how long he worked, never
    /// that he stopped early. The main window stays closed.
    private func endFocus() {
        hoveringFocus = false
        guard let session = FocusSessions.end(context: modelContext, appState: appState, companion: companion) else { return }
        flash(String(format: Copy.focusSummary, session.actualDurationFormatted), seconds: 4)
    }

    /// One click: ten minutes on this task, right here in the menu bar.
    private func focusTen(on task: TaskItem) {
        hoveredAnchor = nil
        FocusSessions.start(task: task, intent: FocusSessions.quickIntent(for: task),
                            planned: TimeInterval(FocusSessions.quickMinutes * 60),
                            context: modelContext, appState: appState, companion: companion)
    }

    private func snooze(_ task: TaskItem, _ change: (TaskItem) -> Void) {
        change(task)
        NotificationService.shared.scheduleReminders(for: task)
        try? modelContext.save()
        hoveredAnchor = nil
    }

    /// One line for today's habits: the next one not yet checked, and how
    /// many are checked. Says nothing about yesterday.
    @ViewBuilder
    private func habitLine(now: Date) -> some View {
        // Skipped today means resting, so it isn't counted at all.
        let todays = habits.filter { $0.occurs(on: now) && !$0.isSkipped(on: now) }
        if !todays.isEmpty {
            let doneCount = todays.filter { $0.isDone(on: now) }.count
            let nextHabit = todays
                .filter { !$0.isDone(on: now) }
                .sorted { ($0.recurrence.placementHour ?? 99) < ($1.recurrence.placementHour ?? 99) }
                .first
            HStack(spacing: 6) {
                Image(systemName: "repeat")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.success)
                    .accessibilityLabel(Copy.a11yHabit)
                if let nextHabit {
                    Text(nextHabit.title)
                        .font(DesignTokens.Typography.caption)
                        .lineLimit(1)
                        .help(nextHabit.schedule)
                } else {
                    Text(Copy.habitDoneToday)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer(minLength: 4)
                Text(String(format: Copy.habitsTodayCount, doneCount, todays.count))
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                if let nextHabit {
                    Button {
                        toggleHabit(nextHabit, on: now, context: modelContext, companion: companion)
                    } label: {
                        Image(systemName: "circle.dashed")
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.Colors.success)
                    }
                    .buttonStyle(.plain)
                    .help(Copy.habitMarkDone)
                    .accessibilityLabel(Copy.habitMarkDone)
                }
            }
            .padding(.horizontal, 8)
            .contextMenu {
                if let nextHabit {
                    Button(Copy.habitSkip) {
                        nextHabit.setSkipped(true, on: now)
                        try? modelContext.save()
                        HabitReminderScheduler.shared.refresh()
                    }
                }
            }
        }
    }

    private func capture(listening: Bool) {
        dismiss()
        AppDelegate.shared?.showCapturePanel(listening: listening)
    }

    /// The only way the big window opens: an explicit click here (or yapi://open).
    private func open(_ section: MainSection) {
        AppDelegate.shared?.noteMainWindowRequested()
        appState.selectedSection = section
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct MenuRow: View {
    let title: String
    let icon: String
    var shortcut: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .frame(width: 16)
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
            .font(DesignTokens.Typography.callout)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(hovering ? DesignTokens.Colors.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Small icon + word button that opens one main-window section.
private struct SectionDoor: View {
    let title: String
    let icon: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(hovering ? DesignTokens.Colors.accent.opacity(0.10) : Color.primary.opacity(0.03),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .onHover { hovering = $0 }
    }
}
