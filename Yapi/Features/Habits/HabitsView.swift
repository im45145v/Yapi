import SwiftUI
import SwiftData

/// The habit tracker: today's habits to tick, every habit with its schedule
/// in plain words, and a quiet two-week strip of check-ins. Filled dots are
/// days he checked off. Other days are plain, never "missed", never red, and
/// there is no streak to lose. Voice capture still makes habits
/// ("every morning eat almonds").
struct HabitsView: View {
    @EnvironmentObject var appState: AppState
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            let active = habits.filter { !$0.isPaused }
            let paused = habits.filter(\.isPaused)
            let todays = active.filter { $0.occurs(on: now) }
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    header
                    if habits.isEmpty {
                        CalmEmptyState(icon: "repeat", title: Copy.habitsEmptyTitle, message: Copy.habitsNone)
                            .padding(.top, DesignTokens.Spacing.xl)
                    } else {
                        todaySection(todays, now: now)
                        VStack(alignment: .leading, spacing: 6) {
                            SectionHeader(title: Copy.habitsAll, subtitle: Copy.habitsLast14)
                            VStack(spacing: 2) {
                                ForEach(active) { habit in
                                    HabitTrackerRow(habit: habit, now: now)
                                }
                            }
                            .glassCard(radius: DesignTokens.CornerRadius.md, padding: 6)
                        }
                        if !paused.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                SectionHeader(title: Copy.habitsPausedTitle)
                                VStack(spacing: 2) {
                                    ForEach(paused) { habit in
                                        HabitTrackerRow(habit: habit, now: now)
                                    }
                                }
                                .glassCard(radius: DesignTokens.CornerRadius.md, padding: 6)
                            }
                        }
                    }
                }
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.sectionHabits)
                    .font(DesignTokens.Typography.hero)
                Text(Copy.habitsSubtitle)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Button {
                appState.creatingHabit = true
            } label: {
                Label(Copy.habitNew, systemImage: "plus")
            }
            .buttonStyle(SoftButtonStyle())
        }
    }

    @ViewBuilder
    private func todaySection(_ todays: [Habit], now: Date) -> some View {
        let counted = todays.filter { !$0.isSkipped(on: now) }
        let done = counted.filter { $0.isDone(on: now) }.count
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.habitsToday,
                          subtitle: todays.isEmpty ? Copy.habitsTodayNone : String(format: Copy.habitsTodayDone, done, counted.count))
            if !todays.isEmpty {
                FlowLayout(spacing: DesignTokens.Spacing.sm) {
                    ForEach(todays) { habit in
                        HabitPebble(habit: habit, day: now)
                    }
                }
            }
        }
    }
}

/// One habit: name, schedule, reminder bell, two-week strip. Click to edit.
struct HabitTrackerRow: View {
    let habit: Habit
    let now: Date
    @State private var editing = false
    @State private var hovering = false

    private var days: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        return (0..<14).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: habit.isPaused ? "pause.circle" : "repeat")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(habit.isPaused ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.success)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(habit.isPaused ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                    .lineLimit(1)
                Text(habit.isPaused ? Copy.habitPaused : habit.scheduleLine)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if habit.remindersOn {
                Image(systemName: "bell")
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .accessibilityLabel(Copy.a11yReminderOn)
            }
            strip
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.05 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { editing = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { editing = true }
        .help(habit.rawInput.isEmpty ? String(format: Copy.habitTimesDone, habit.doneCount) : String(format: Copy.habitFromWords, habit.rawInput))
        .modifier(HabitMenu(habit: habit, editing: $editing, day: now))
        .sheet(isPresented: $editing) { HabitEditorSheet(habit: habit) }
    }

    /// Filled = checked off. Moon = resting that day. Plain ring = a day it
    /// was on the schedule. Nothing at all on days it doesn't happen.
    private var strip: some View {
        HStack(spacing: 3) {
            ForEach(days, id: \.self) { day in
                let isToday = Calendar.current.isDate(day, inSameDayAs: now)
                Group {
                    if habit.isDone(on: day) {
                        Circle().fill(DesignTokens.Colors.success)
                    } else if habit.isSkipped(on: day) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 6))
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    } else if habit.recurrence.occurs(on: day) {
                        Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 8, height: 8)
                .overlay(
                    Circle()
                        .strokeBorder(isToday ? DesignTokens.Colors.accent.opacity(0.7) : Color.clear, lineWidth: 1)
                        .frame(width: 11, height: 11)
                )
                .help(Format.day(day))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: Copy.habitTimesDone, habit.doneCount))
    }
}
