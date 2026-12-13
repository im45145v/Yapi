import SwiftUI
import SwiftData

/// Flexible focus timer (10, 15 or 25 minutes) with a quiet body double:
/// say what you'll work on, the companion works beside you, and a short
/// check-in at the end. In flow? Keep going adds 5 minutes. All optional.
struct PomodoroView: View {
    let task: TaskItem?
    /// Debug screenshots only: show the running state without a session.
    var previewRunning = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CompanionService.enabledKey) private var showPet = true

    private enum Phase { case setup, running, checkIn }

    @State private var phase: Phase = .setup
    @State private var selectedDuration = 1500
    @State private var intention = ""
    @State private var checkIn = ""
    @State private var endsAt = Date()
    @State private var keptGoing = false
    @State private var session: PomodoroSession?
    /// Set when Delete all or Replace import is about to delete every
    /// session and task: nothing here reads them again, and the sheet closes.
    @State private var released = false

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Text(Copy.pomodoroTitle)
                .font(DesignTokens.Typography.title3)
            if !released, let task {
                Text(task.title)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .lineLimit(1)
            }
            switch phase {
            case .setup: setup
            case .running: running
            case .checkIn: checkInView
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 400)
        .onAppear {
            guard previewRunning else { return }
            intention = task?.tinyNextStep.isEmpty == false ? task!.tinyNextStep : Copy.bodyDoublingIntentionPlaceholder
            endsAt = Date().addingTimeInterval(14 * 60 + 32)
            phase = .running
        }
        .onDisappear {
            // Closing the sheet mid-session still records the time spent.
            if !released, phase != .setup, let session, session.endedAt == nil { finish() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .yapiSessionsWillBeDeleted)) { _ in
            released = true
            // start() only inserts the session, so it may not be in the store
            // yet: a wipe in another context would miss it and autosave would
            // store it later. Delete it here, before the wipe, either way.
            if let session {
                modelContext.delete(session)
                try? modelContext.save()
            }
            session = nil
            dismiss()
        }
    }

    // MARK: - Setup

    private var setup: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Text(Copy.pomodoroChooseLength)
                .font(DesignTokens.Typography.body)
            Picker(Copy.pomodoroChooseLength, selection: $selectedDuration) {
                Text(Copy.pomodoro10).tag(600)
                Text(Copy.pomodoro15).tag(900)
                Text(Copy.pomodoro25).tag(1500)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.bodyDoublingIntentionPrompt)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField(Copy.bodyDoublingIntentionPlaceholder, text: $intention)
                    .textFieldStyle(.roundedBorder)
            }

            Text(Copy.pomodoroNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(Copy.cancel) { dismiss() }
                    .buttonStyle(SoftButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(Copy.pomodoroStart, action: start)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear {
            if intention.isEmpty, let step = task?.tinyNextStep, !step.isEmpty { intention = step }
        }
    }

    // MARK: - Running

    private var running: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(endsAt.timeIntervalSince(context.date).rounded()))
            VStack(spacing: DesignTokens.Spacing.md) {
                // The pet's own caption already says it is working alongside you.
                if showPet { CompanionPetView(mood: .working) }
                if !intention.isEmpty {
                    Text(intention)
                        .font(DesignTokens.Typography.callout)
                        .multilineTextAlignment(.center)
                }
                Text(String(format: Copy.pomodoroRunning, left / 60, left % 60))
                    .font(DesignTokens.Typography.timer)
                    .monospacedDigit()
                    .accessibilityLabel(Copy.a11yTimeLeft)
                    .accessibilityValue(Format.spokenMinutes(TimeInterval(left)))

                if left == 0 {
                    Text(Copy.pomodoroTimeUp)
                        .font(DesignTokens.Typography.body)
                    HStack {
                        Button(Copy.pomodoroTakeBreak) { phase = .checkIn }
                            .buttonStyle(SoftButtonStyle())
                        Button(Copy.pomodoroKeepGoing) {
                            keptGoing = true
                            endsAt = Date().addingTimeInterval(300)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                } else {
                    Button(Copy.pomodoroStop) { phase = .checkIn }
                        .buttonStyle(SoftButtonStyle())
                }
            }
        }
    }

    // MARK: - Check-in

    private var checkInView: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(Copy.bodyDoublingCheckin)
                .font(DesignTokens.Typography.body)
            TextField(Copy.bodyDoublingCheckinPlaceholder, text: $checkIn)
                .textFieldStyle(.roundedBorder)
            Text(Copy.pomodoroBreakNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
            HStack {
                Spacer()
                Button(Copy.focusDone) {
                    finish()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: - Actions

    private func start() {
        let s = PomodoroSession(plannedDuration: selectedDuration, taskTitle: task?.title ?? "")
        s.intention = intention.trimmingCharacters(in: .whitespacesAndNewlines)
        modelContext.insert(s)
        session = s
        endsAt = Date().addingTimeInterval(TimeInterval(selectedDuration))
        phase = .running
    }

    private func finish() {
        guard !released, let session, session.endedAt == nil else { return }
        session.checkIn = checkIn.trimmingCharacters(in: .whitespacesAndNewlines)
        session.end(keptGoing: keptGoing)
        try? modelContext.save()
    }
}
