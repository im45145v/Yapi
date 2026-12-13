import SwiftUI

/// The one place a Google Calendar event can be created from: he sees the
/// title, day, time and length, can change any of them, and only his click on
/// "Add to Google Calendar" sends it. Used in the capture bar and from a task.
struct EventConfirmCard: View {
    @State var proposal: EventProposal
    /// Shown when the card came from the bar: keep it as a normal task instead.
    var onSaveAsTask: (() -> Void)?
    var onCancel: () -> Void
    var onAdded: (EventProposal) -> Void = { _ in }

    @ObservedObject private var composio = ComposioCalendarService.shared
    @State private var phase: Phase = .editing

    enum Phase: Equatable {
        case editing
        case adding
        case added(String?)
        case failed(String)
    }

    private static let lengths = [15, 30, 45, 60, 90, 120, 180]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .accessibilityHidden(true)
                Text(Copy.eventCardTitle)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer(minLength: 0)
                if case .added = phase {} else {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(Copy.eventCardNotNow)
                    .accessibilityLabel(Copy.eventCardNotNow)
                }
            }

            TextField(Copy.eventCardTitlePlaceholder, text: $proposal.title)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13))
                .disabled(phase != .editing)

            HStack(spacing: 8) {
                DatePicker("", selection: $proposal.start, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .accessibilityLabel(Copy.a11yEventStart)
                    .disabled(phase != .editing)
                Picker("", selection: $proposal.durationMinutes) {
                    ForEach(lengthOptions, id: \.self) { m in Text(Format.minutes(TimeInterval(m * 60))).tag(m) }
                }
                .labelsHidden()
                .frame(width: 84)
                .accessibilityLabel(Copy.a11yEventLength)
                .disabled(phase != .editing)
                Spacer(minLength: 0)
            }

            if !proposal.timeWasStated || !proposal.durationWasStated, phase == .editing {
                Text(guessNote)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }

            footer
        }
        .padding(10)
        .background(DesignTokens.Colors.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DesignTokens.Colors.accent.opacity(0.25)))
    }

    private var lengthOptions: [Int] {
        Self.lengths.contains(proposal.durationMinutes) ? Self.lengths : (Self.lengths + [proposal.durationMinutes]).sorted()
    }

    private var guessNote: String {
        switch (proposal.timeWasStated, proposal.durationWasStated) {
        case (false, false): return Copy.eventCardGuessBoth
        case (false, true): return Copy.eventCardGuessTime
        default: return Copy.eventCardGuessLength
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch phase {
        case .editing, .failed:
            VStack(alignment: .leading, spacing: 6) {
                if case .failed(let message) = phase {
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if composio.isConnected {
                        Button(Copy.eventCardAdd, action: add)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(proposal.title.trimmingCharacters(in: .whitespaces).isEmpty)
                    } else {
                        Button(Copy.eventCardConnectFirst) { AppDelegate.shared?.openSettings() }
                            .controlSize(.small)
                    }
                    if let onSaveAsTask {
                        Button(Copy.eventCardSaveAsTask, action: onSaveAsTask)
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        case .adding:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(Copy.eventCardAdding)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        case .added(let link):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DesignTokens.Colors.success)
                    .accessibilityHidden(true)
                Text(Copy.eventCardAdded)
                    .font(.system(size: 11.5))
                if let link, let url = URL(string: link) {
                    Button(Copy.eventCardOpen) { NSWorkspace.shared.open(url) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(DesignTokens.Colors.accent)
                }
                Spacer(minLength: 0)
                Button(Copy.eventCardDone, action: onCancel)
                    .controlSize(.small)
            }
        }
    }

    private func add() {
        phase = .adding
        let p = proposal
        Task { @MainActor in
            do {
                let created = try await composio.createEvent(p)
                phase = .added(created.link)
                onAdded(p)
            } catch {
                phase = .failed(ComposioCalendarService.describe(error))
            }
        }
    }
}

/// From a task row: the same card in a small sheet.
struct AddTaskToCalendarSheet: View {
    let task: TaskItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        EventConfirmCard(
            proposal: Self.proposal(for: task),
            onSaveAsTask: nil,
            onCancel: { dismiss() }
        )
        .padding(14)
        .frame(width: 400)
    }

    static func proposal(for task: TaskItem, now: Date = Date()) -> EventProposal {
        let cal = Calendar.current
        let timeKnown = task.scheduledTime != nil
        let start: Date
        if let t = task.scheduledTime {
            start = t
        } else if let d = task.scheduledDate, !cal.isDate(d, inSameDayAs: now) {
            start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d
        } else {
            let next = cal.date(byAdding: .hour, value: 1, to: now) ?? now
            start = cal.date(bySetting: .minute, value: 0, of: next) ?? next
        }
        let minutes = task.durationWasStated ? Int((task.duration / 60).rounded()) : EventProposal.defaultMinutes
        return EventProposal(title: task.title, start: start, durationMinutes: max(5, minutes),
                             durationWasStated: task.durationWasStated, timeWasStated: timeKnown)
    }
}
