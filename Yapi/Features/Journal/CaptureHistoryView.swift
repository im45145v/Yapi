import SwiftUI
import SwiftData

/// Everything he said or typed into the capture bar, newest first, searchable.
/// Lives inside Journal (a window he opens), never as its own window.
struct CaptureHistoryView: View {
    let search: String
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var records: [CaptureRecord]

    private var filtered: [CaptureRecord] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return records }
        return records.filter {
            $0.text.localizedCaseInsensitiveContains(q) || $0.heardText.localizedCaseInsensitiveContains(q)
        }
    }

    private var groups: [(day: Date, items: [CaptureRecord])] {
        let grouped = Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.createdAt) }
        return grouped.keys.sorted(by: >).map { (day: $0, items: grouped[$0] ?? []) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            if records.isEmpty {
                CalmEmptyState(icon: "text.bubble", title: Copy.capturesEmptyTitle, message: Copy.capturesEmptyHint)
            } else if filtered.isEmpty {
                Text(Copy.capturesNoMatch)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                ForEach(groups, id: \.day) { group in
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        SectionHeader(title: Format.when(day: group.day, time: nil) ?? Format.day(group.day))
                        ForEach(group.items) { record in
                            row(record)
                        }
                    }
                }
            }
        }
    }

    private func row(_ record: CaptureRecord) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: record.spoken ? "waveform" : "keyboard")
                .font(.system(size: 12))
                .foregroundStyle(record.spoken ? DesignTokens.Colors.recording : DesignTokens.Colors.accent)
                .frame(width: 18)
                .help(record.spoken ? Copy.capturesSpoken : Copy.capturesTyped)
                .accessibilityLabel(record.spoken ? Copy.capturesSpoken : Copy.capturesTyped)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.text)
                    .font(DesignTokens.Typography.body)
                    .textSelection(.enabled)
                HStack(spacing: 6) {
                    Text(Format.time(record.createdAt))
                    Text(String(format: record.taskCount == 1 ? Copy.capturesOneTask : Copy.capturesNTasks, record.taskCount))
                    if record.heardText != record.text {
                        Text(Copy.capturesSpellingFixed)
                            .help(String(format: Copy.taskYouSaid, record.heardText))
                    }
                    if !record.languageCode.isEmpty, !record.languageCode.hasPrefix("en") {
                        Text(SpeechService.displayName(Locale(identifier: record.languageCode)))
                    }
                }
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
            Spacer()
        }
        .glassCard(radius: DesignTokens.CornerRadius.md, padding: 10)
        .contextMenu {
            Button(Copy.journalCopyText) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(record.text, forType: .string)
            }
            Button(Copy.capturesDelete, role: .destructive) {
                modelContext.delete(record)
                try? modelContext.save()
            }
        }
    }
}
