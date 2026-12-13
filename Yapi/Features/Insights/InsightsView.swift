import SwiftUI
import SwiftData
import Charts

/// Patterns: opt-in, local-only, curious not judgmental.
/// Shows when your day tends to flow, your longest unbroken stretch, where
/// time went, and focus time given. No scores, no "wasted", no comparisons.
struct InsightsView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @ObservedObject private var tracker = UsageTracker.shared

    @Query(sort: \FocusSession.startTime, order: .reverse) private var sessions: [FocusSession]
    @Query(filter: #Predicate<TaskItem> { $0.returnCount > 0 }) private var comebackTasks: [TaskItem]
    @Query(sort: \CaptureRecord.createdAt) private var captureRecords: [CaptureRecord]

    @State private var rangeDays = 7
    @State private var report: UsageReport?
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                header
                if tracker.isEnabled {
                    controls
                    capturesCard
                    methodsCards
                    if let report, !report.isEmpty {
                        observations(report)
                        rhythmChart(report)
                        topApps(report)
                    } else {
                        CalmEmptyState(icon: "leaf", title: Copy.insightsNoData, message: Copy.insightsNoDataHint)
                            .glassCard()
                    }
                    focusOnlyCard
                    privacyFooter
                } else {
                    methodsCards
                    optInCard
                    focusOnlyCard
                }
            }
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear(perform: reload)
        .onChange(of: rangeDays) { _, _ in reload() }
        .onChange(of: tracker.revision) { _, _ in reload() }
        .onChange(of: tracker.isEnabled) { _, _ in reload() }
        .alert(Copy.insightsDeleteConfirm, isPresented: $confirmDelete) {
            Button(Copy.cancel, role: .cancel) {}
            Button(Copy.insightsDeleteAll, role: .destructive) {
                tracker.deleteAllData()
                reload()
            }
        } message: {
            Text(Copy.insightsDeleteMessage)
        }
    }

    private func reload() {
        guard tracker.isEnabled else { report = nil; return }
        let segments = tracker.segments(in: modelContext, days: rangeDays)
        let focus = sessions.compactMap { s -> FocusSegment? in
            guard s.completed else { return nil }
            return FocusSegment(start: s.startTime, duration: s.actualDuration)
        }
        report = UsageInsightsEngine.report(
            samples: segments,
            focus: focus,
            comebackTasks: comebackTasks.count,
            days: rangeDays
        )
    }

    // MARK: - Captures (Yapi's own records; shown only after opting in)

    private var captureStats: CaptureStats {
        CaptureStats.make(
            captureRecords.map { CaptureEvent(date: $0.createdAt, spoken: $0.spoken, taskCount: $0.taskCount) },
            rangeDays: rangeDays
        )
    }

    private var capturesCard: some View {
        let stats = captureStats
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.insightsCapturesTitle)
            if stats.firstCapture == nil {
                Text(Copy.insightsCapturesNone)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                HStack(spacing: DesignTokens.Spacing.lg) {
                    statPill(value: stats.captures, label: Copy.insightsCapturesCount)
                    statPill(value: stats.tasks, label: Copy.insightsCapturesTasks)
                    statPill(value: stats.spoken, label: Copy.insightsCapturesSpoken)
                    statPill(value: stats.typed, label: Copy.insightsCapturesTyped)
                    statPill(value: stats.daysWithCaptures, label: Copy.insightsCapturesDays)
                }
                captureGrid(stats.daily)
                if let first = stats.firstCapture {
                    Text(String(format: Copy.insightsCapturesSince, Format.day(first)))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
        }
        .glassCard()
    }

    private func statPill(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(DesignTokens.Typography.title2)
                .monospacedDigit()
            Text(label)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    /// Twelve quiet weeks, one square per day, oldest left. Empty days are
    /// just empty: no red, no "missed".
    private func captureGrid(_ daily: [Int]) -> some View {
        let weeks = stride(from: 0, to: daily.count, by: 7).map { Array(daily[$0..<min($0 + 7, daily.count)]) }
        let peak = max(1, daily.max() ?? 1)
        return HStack(alignment: .top, spacing: 3) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                VStack(spacing: 3) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, count in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(count == 0 ? Color.primary.opacity(0.06) : DesignTokens.Colors.accent.opacity(0.25 + 0.6 * Double(count) / Double(peak)))
                            .frame(width: 9, height: 9)
                    }
                }
            }
        }
        .accessibilityLabel(Copy.insightsCapturesGrid)
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Copy.insightsTitle)
                .font(DesignTokens.Typography.hero)
            Label(Copy.insightsPrivacy, systemImage: "lock.fill")
                .font(DesignTokens.Typography.callout)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    private var optInCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Label(Copy.insightsOptInTitle, systemImage: "sparkles")
                .font(DesignTokens.Typography.title3)
            Text(Copy.insightsOptIn)
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            VStack(alignment: .leading, spacing: 6) {
                Label(Copy.insightsStores, systemImage: "checkmark.circle")
                Label(Copy.insightsNeverStores, systemImage: "xmark.circle")
                Label(Copy.insightsNoPermission, systemImage: "hand.raised")
                Label(Copy.insightsRetention, systemImage: "clock.arrow.circlepath")
            }
            .font(DesignTokens.Typography.callout)
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            Button(Copy.insightsTurnOn) { tracker.isEnabled = true }
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 220)
        }
        .glassCard(padding: DesignTokens.Spacing.lg)
    }

    private var controls: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Picker("", selection: $rangeDays) {
                Text(Copy.insightsRangeToday).tag(1)
                Text(Copy.insightsRangeWeek).tag(7)
                Text(Copy.insightsRangeMonth).tag(30)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 280)

            Spacer()

            if tracker.isPaused {
                Button(Copy.insightsResume) { tracker.resume() }
                    .buttonStyle(SoftButtonStyle())
            } else {
                Button(Copy.insightsPauseHour) { tracker.pause() }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.textSecondary))
            }
        }
    }

    private func observations(_ report: UsageReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.insightsNoticed)
            if report.observations.isEmpty {
                Text(Copy.insightsNoData)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            ForEach(report.observations) { obs in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(for: obs.kind))
                        .foregroundStyle(DesignTokens.Colors.accent)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    Text(obs.text)
                        .font(DesignTokens.Typography.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(String(format: Copy.insightsTracked, Format.minutes(report.totalTracked)))
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .padding(.top, 4)
        }
        .glassCard(padding: DesignTokens.Spacing.lg)
    }

    private func rhythmChart(_ report: UsageReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.insightsRhythm, subtitle: Copy.insightsRhythmHint)
            Chart(report.hourly) { bucket in
                BarMark(
                    x: .value(Copy.insightsHour, bucket.hour),
                    y: .value(Copy.insightsMinutes, bucket.duration / 60 / Double(max(1, report.activeDays)))
                )
                .foregroundStyle(DesignTokens.Colors.accentGradient)
                .cornerRadius(3)
            }
            .chartXScale(domain: 0...23)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let hour = value.as(Int.self) { Text(UsageInsightsEngine.hourLabel(hour)) }
                    }
                }
            }
            .frame(height: 160)
        }
        .glassCard(padding: DesignTokens.Spacing.lg)
    }

    private func topApps(_ report: UsageReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            SectionHeader(title: Copy.insightsWhereTimeWent, subtitle: Copy.insightsExcludeHint)
            ForEach(report.topApps) { app in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(app.appName).font(DesignTokens.Typography.callout)
                        Spacer()
                        Text(Format.minutes(app.duration))
                            .font(DesignTokens.Typography.caption.monospacedDigit())
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    GeometryReader { geo in
                        Capsule()
                            .fill(DesignTokens.Colors.accent.opacity(0.55))
                            .frame(width: max(4, geo.size.width * app.share))
                    }
                    .frame(height: 5)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(app.appName)
                .accessibilityValue(Format.spokenMinutes(app.duration))
                .contextMenu {
                    Button(String(format: Copy.insightsExcludeApp, app.appName)) {
                        tracker.exclude(bundleID: app.bundleID)
                    }
                }
            }
        }
        .glassCard(padding: DesignTokens.Spacing.lg)
    }

    /// Focus time is shown even with app tracking off: it's Yapi's own data.
    @ViewBuilder
    private var focusOnlyCard: some View {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let recent = sessions.filter { $0.completed && $0.startTime >= weekAgo }
        if !recent.isEmpty || !comebackTasks.isEmpty {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                SectionHeader(title: Copy.insightsYapiOwn)
                if !recent.isEmpty {
                    Label(String(format: Copy.obsFocus, Format.minutes(recent.reduce(0) { $0 + $1.actualDuration }), recent.count),
                          systemImage: "timer")
                }
                if !comebackTasks.isEmpty {
                    Label(String(format: Copy.obsComeback, comebackTasks.count), systemImage: "arrow.uturn.left.circle")
                }
            }
            .font(DesignTokens.Typography.body)
            .glassCard(padding: DesignTokens.Spacing.lg)
        }
    }

    /// Time guesses vs real time, and the weekly review door. Local only.
    private var methodsCards: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            // Cumulative only: things done and times you came back. Never resets.
            PetTallyLine(asCard: true)
            TimeEstimationInsightView()
            HStack(spacing: DesignTokens.Spacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Copy.weeklyReviewTitle)
                        .font(DesignTokens.Typography.bodyBold)
                    Text(Copy.weeklyReviewHelp)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer()
                Button(Copy.weeklyReviewOpen) { appState.showingWeeklyReview = true }
                    .buttonStyle(SoftButtonStyle())
            }
            .glassCard()
        }
    }

    private var privacyFooter: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(Copy.insightsStores)
            Text(Copy.insightsNeverStores)
            Text(Copy.insightsRetention)
            if tracker.excludedBundleIDs.count > 3 {
                Text(String(format: Copy.insightsExcludedCount, tracker.excludedBundleIDs.count - 3))
            }
            HStack {
                Button(Copy.insightsTurnOff) { tracker.isEnabled = false }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.textSecondary))
                Button(Copy.insightsDeleteAll) { confirmDelete = true }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.warm))
            }
            .padding(.top, 4)
        }
        .font(DesignTokens.Typography.caption)
        .foregroundStyle(DesignTokens.Colors.textTertiary)
    }

    private func icon(for kind: UsageObservation.Kind) -> String {
        switch kind {
        case .rhythm: return "sun.and.horizon"
        case .stretch: return "water.waves"
        case .switching: return "arrow.left.arrow.right"
        case .focus: return "timer"
        case .comeback: return "arrow.uturn.left.circle"
        case .apps: return "square.grid.2x2"
        }
    }
}
