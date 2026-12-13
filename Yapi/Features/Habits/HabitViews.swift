import SwiftUI
import SwiftData

// Habits look different from one-off tasks on purpose: a soft green dashed
// outline and a repeat mark. Checking one off is a small win; an unchecked
// day just stays unchecked. No streaks, no "missed", nothing turns red.

/// Context menu shared by every habit view.
struct HabitMenu: ViewModifier {
    let habit: Habit
    @Binding var editing: Bool
    /// The day the menu is about (for Skip today).
    var day: Date = Date()
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(Copy.habitEdit) { editing = true }
            if habit.occurs(on: day), !habit.isDone(on: day), Calendar.current.startOfDay(for: day) >= Calendar.current.startOfDay(for: Date()) {
                Button(habit.isSkipped(on: day) ? Copy.habitUnskip : Copy.habitSkip) {
                    habit.setSkipped(!habit.isSkipped(on: day), on: day)
                    try? modelContext.save()
                    HabitReminderScheduler.shared.refresh()
                }
            }
            Button(habit.isPaused ? Copy.habitResume : Copy.habitPause) {
                habit.isPaused.toggle()
                try? modelContext.save()
                HabitReminderScheduler.shared.refresh()
            }
            Divider()
            Button(Copy.habitDelete) {
                modelContext.delete(habit)
                try? modelContext.save()
                HabitReminderScheduler.shared.refresh()
            }
        }
    }
}

/// Toggles today's (or a past day's) check-in. Future days can't be checked.
@MainActor
func toggleHabit(_ habit: Habit, on day: Date, context: ModelContext, companion: CompanionService) {
    guard Calendar.current.startOfDay(for: day) <= Calendar.current.startOfDay(for: Date()) else { return }
    let wasDone = habit.isDone(on: day)
    withAnimation(DesignTokens.Animation.gentle) {
        habit.toggle(on: day)
        if !wasDone { habit.setSkipped(false, on: day) }
    }
    try? context.save()
    if !wasDone { companion.reactToHabit() }
    // A checked-off day has nothing left to remind about.
    HabitReminderScheduler.shared.refresh()
}

/// Compact habit chip for "Any time" habits on a day.
struct HabitPebble: View {
    let habit: Habit
    let day: Date
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService
    @State private var editing = false

    var body: some View {
        let done = habit.isDone(on: day)
        let resting = habit.isSkipped(on: day)
        let future = Calendar.current.startOfDay(for: day) > Calendar.current.startOfDay(for: Date())
        HStack(spacing: 8) {
            Button {
                toggleHabit(habit, on: day, context: modelContext, companion: companion)
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : (resting ? "moon.zzz" : "circle.dashed"))
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.Colors.success.opacity(future ? 0.4 : 1))
            }
            .buttonStyle(.plain)
            .disabled(future)
            .help(done ? Copy.habitUndoDone : Copy.habitMarkDone)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.title)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(done ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                    .lineLimit(1)
                Text(resting ? Copy.habitSkippedToday : habit.scheduleLine)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .lineLimit(1)
            }
        }
        .opacity(resting ? 0.7 : 1)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(DesignTokens.Colors.success.opacity(done ? 0.12 : 0.05),
                    in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous)
                .strokeBorder(DesignTokens.Colors.success.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        )
        .help(habit.rawInput.isEmpty ? habit.title : String(format: Copy.habitFromWords, habit.rawInput))
        .modifier(HabitMenu(habit: habit, editing: $editing, day: day))
        .sheet(isPresented: $editing) { HabitEditorSheet(habit: habit) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(habit.title), \(habit.scheduleLine)\(done ? ", " + Copy.habitDoneToday : (resting ? ", " + Copy.habitSkippedToday : ""))")
    }
}

/// A habit with a set time, sitting in the day's river among tasks.
struct HabitRiverRow: View {
    let habit: Habit
    let day: Date
    let time: Date
    let now: Date
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService
    @State private var editing = false

    var body: some View {
        let done = habit.isDone(on: day)
        let resting = habit.isSkipped(on: day)
        let past = time < now
        HStack(alignment: .center, spacing: DesignTokens.Spacing.md) {
            Text(Format.time(time))
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(past ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                .frame(width: 58, alignment: .trailing)
            Image(systemName: "repeat")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(DesignTokens.Colors.success)
                .frame(width: 4)
                .accessibilityLabel(Copy.a11yHabit)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(done ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                    .accessibilityValue(done ? Copy.habitDoneToday : "")
                Text(resting ? Copy.habitSkippedToday : habit.scheduleLine)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
            Spacer()
            Button {
                toggleHabit(habit, on: day, context: modelContext, companion: companion)
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 18))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .disabled(Calendar.current.startOfDay(for: day) > Calendar.current.startOfDay(for: Date()))
            .help(done ? Copy.habitUndoDone : Copy.habitMarkDone)
            .accessibilityLabel(done ? Copy.habitUndoDone : Copy.habitMarkDone)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous)
                .fill(DesignTokens.Colors.success.opacity(done ? 0.10 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous)
                .strokeBorder(DesignTokens.Colors.success.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        )
        .opacity(past ? 0.75 : 1) // past ones fade like past tasks, never red
        .help(habit.rawInput.isEmpty ? habit.title : String(format: Copy.habitFromWords, habit.rawInput))
        .modifier(HabitMenu(habit: habit, editing: $editing, day: day))
        .sheet(isPresented: $editing) { HabitEditorSheet(habit: habit) }
    }
}

/// All habits, for the Calendar page. Click one to edit.
struct HabitListCard: View {
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @EnvironmentObject var appState: AppState
    @State private var editingHabit: Habit?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                SectionHeader(title: Copy.habitsTitle, subtitle: Copy.timelineHabitsHint)
                Button {
                    appState.creatingHabit = true
                } label: {
                    Label(Copy.habitNew, systemImage: "plus")
                }
                .buttonStyle(SoftButtonStyle())
            }
            if habits.isEmpty {
                Text(Copy.habitsNone)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                ForEach(habits) { habit in
                    Button {
                        editingHabit = habit
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "repeat")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DesignTokens.Colors.success)
                                .accessibilityHidden(true)
                            Text(habit.title)
                                .font(DesignTokens.Typography.callout)
                                .foregroundStyle(habit.isPaused ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
                            Spacer()
                            if habit.remindersOn {
                                Image(systemName: "bell")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                                    .accessibilityLabel(Copy.a11yReminderOn)
                            }
                            Text(habit.isPaused ? Copy.habitPaused : habit.scheduleLine)
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(String(format: Copy.habitTimesDone, habit.doneCount))
                }
            }
        }
        .glassCard()
        .sheet(item: $editingHabit) { habit in
            HabitEditorSheet(habit: habit)
        }
    }
}

// MARK: - Editor

/// Small sheet to make or change a habit. Times only when he turns them on.
struct HabitEditorSheet: View {
    let habit: Habit?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    enum RepeatMode: String, CaseIterable, Identifiable {
        case daily, weekdays, days, interval, cron
        var id: String { rawValue }
        var title: String {
            switch self {
            case .daily: return Copy.habitRepeatDaily
            case .weekdays: return Copy.habitRepeatWeekdays
            case .days: return Copy.habitRepeatDays
            case .interval: return Copy.habitRepeatInterval
            case .cron: return Copy.habitRepeatCron
            }
        }
    }

    @State private var title = ""
    @State private var anchor = ""
    @State private var mode: RepeatMode = .daily
    @State private var days: Set<Int> = [2]
    @State private var interval = 2
    @State private var hasTime = false
    @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var remind = false
    @State private var cronText = "0 8 * * *"
    @State private var loaded = false

    /// Monday first.
    private let dayOrder = [2, 3, 4, 5, 6, 7, 1]

    private var cron: CronSchedule? { CronSchedule(cronText) }
    private var canRemind: Bool {
        mode == .cron ? (cron.map { $0.hours.count == 1 && $0.minutes.count == 1 } ?? false) : hasTime
    }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && (mode != .cron || cron != nil)
            && (mode != .days || !days.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(habit == nil ? Copy.habitNew : Copy.habitEdit)
                .font(DesignTokens.Typography.title3)

            TextField(Copy.habitNamePlaceholder, text: $title)
                .textFieldStyle(.roundedBorder)
            
            VStack(alignment: .leading, spacing: 4) {
                TextField(Copy.habitAnchorPlaceholder, text: $anchor)
                    .textFieldStyle(.roundedBorder)
                Text(Copy.habitAnchorHelp)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Picker(Copy.habitRepeat, selection: $mode) {
                ForEach(RepeatMode.allCases) { m in Text(m.title).tag(m) }
            }
            .pickerStyle(.menu)

            switch mode {
            case .days:
                HStack(spacing: 6) {
                    ForEach(dayOrder, id: \.self) { d in
                        let on = days.contains(d)
                        Button {
                            if on { days.remove(d) } else { days.insert(d) }
                        } label: {
                            Text(Copy.weekdayShort[d - 1])
                                .font(DesignTokens.Typography.captionBold)
                                .frame(width: 26, height: 26)
                                .background(on ? DesignTokens.Colors.success.opacity(0.25) : Color.primary.opacity(0.05), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Copy.weekdayPlural[d - 1])
                        .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : [])
                    }
                }
            case .interval:
                Stepper(String(format: Copy.habitEveryNDays, interval), value: $interval, in: 2...30)
            case .cron:
                VStack(alignment: .leading, spacing: 4) {
                    TextField(Copy.habitCronField, text: $cronText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                    Text(cron?.describe() ?? Copy.habitCronInvalid)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(cron == nil ? DesignTokens.Colors.warm : DesignTokens.Colors.textSecondary)
                    Text(Copy.habitCronHelp)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            default:
                EmptyView()
            }

            if mode != .cron {
                Toggle(Copy.habitHasTime, isOn: $hasTime)
                if hasTime {
                    DatePicker(Copy.habitTime, selection: $time, displayedComponents: .hourAndMinute)
                } else {
                    Text(habit?.recurrence.partOfDay.map { Recurrence.partText($0) } ?? Copy.habitAnyTime)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }

            Toggle(Copy.habitRemind, isOn: $remind)
                .disabled(!canRemind)
            Text(canRemind ? Copy.habitRemindWhileRunning : Copy.habitRemindNeedsTime)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if let habit {
                    Button(Copy.habitDelete) {
                        modelContext.delete(habit)
                        try? modelContext.save()
                        HabitReminderScheduler.shared.refresh()
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer()
                Button(Copy.habitCancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(Copy.habitSave) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 380)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let habit else { return }
        let r = habit.recurrence
        title = habit.title
        anchor = habit.anchorBehavior
        remind = habit.remindersOn
        switch r.kind {
        case .cron:
            mode = .cron
            cronText = r.cron ?? cronText
        case .weekly:
            let set = Set(r.weekdays)
            mode = set == [2, 3, 4, 5, 6] ? .weekdays : .days
            days = set
        case .daily:
            mode = r.intervalDays > 1 ? .interval : .daily
            interval = max(2, r.intervalDays)
        }
        if let h = r.hour {
            hasTime = true
            time = Calendar.current.date(bySettingHour: h, minute: r.minute ?? 0, second: 0, of: Date()) ?? time
        } else if let placement = r.placementHour {
            // Prefill the picker near the words he used; only used if he turns time on.
            time = Calendar.current.date(bySettingHour: placement, minute: 0, second: 0, of: Date()) ?? time
        }
    }

    private func save() {
        var r = Recurrence()
        let old = habit?.recurrence
        r.anchorDay = old?.anchorDay ?? Calendar.current.startOfDay(for: Date())
        switch mode {
        case .daily: r.kind = .daily
        case .weekdays: r.kind = .weekly; r.weekdays = [2, 3, 4, 5, 6]
        case .days: r.kind = .weekly; r.weekdays = days.sorted()
        case .interval: r.kind = .daily; r.intervalDays = interval
        case .cron: r.kind = .cron; r.cron = cron?.expression
        }
        if mode != .cron {
            if hasTime {
                let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                r.hour = c.hour
                r.minute = c.minute
            } else {
                r.partOfDay = old?.partOfDay
            }
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAnchor = anchor.trimmingCharacters(in: .whitespacesAndNewlines)
        if let habit {
            habit.title = cleanTitle
            habit.anchorBehavior = cleanAnchor
            habit.recurrence = r
            habit.remindersOn = remind && canRemind
        } else {
            let made = Habit(title: cleanTitle, rawInput: cleanTitle, recurrence: r)
            made.anchorBehavior = cleanAnchor
            made.remindersOn = remind && canRemind
            modelContext.insert(made)
        }
        try? modelContext.save()
        let wantsReminders = remind && canRemind
        Task { @MainActor in
            if wantsReminders, !NotificationService.shared.isAuthorized {
                await NotificationService.shared.requestAuthorization()
            }
            HabitReminderScheduler.shared.refresh()
        }
        dismiss()
    }
}
