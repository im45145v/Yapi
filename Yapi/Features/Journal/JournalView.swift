import SwiftUI
import SwiftData

/// Voice journal: a dumb, timestamped dump. Record, it transcribes on this Mac,
/// play it back any time. No counts, no streaks, no analysis.
struct JournalView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \JournalEntry.timestamp, order: .reverse) private var entries: [JournalEntry]
    @Query(sort: \ThoughtCheckEntry.createdAt, order: .reverse) private var thoughtChecks: [ThoughtCheckEntry]

    @StateObject private var player = JournalAudioPlayer()
    @State private var showingRecorder = false
    @State private var typedNote = ""
    @State private var search = ""
    @State private var showCaptures = false

    private var filtered: [JournalEntry] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    /// Entries grouped by day, newest first.
    private var groups: [JournalDayGroup] {
        let grouped = Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.timestamp) }
        return grouped.keys.sorted(by: >).map { JournalDayGroup(day: $0, items: grouped[$0] ?? []) }
    }

    /// Saved thought checks, newest first, matching the search, at most 30.
    private var shownThoughtChecks: [ThoughtCheckEntry] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let matching = q.isEmpty ? thoughtChecks : thoughtChecks.filter {
            $0.worry.localizedCaseInsensitiveContains(q)
                || $0.kinderThought.localizedCaseInsensitiveContains(q)
                || $0.smallestStep.localizedCaseInsensitiveContains(q)
                || $0.aboutWhat.localizedCaseInsensitiveContains(q)
        }
        return Array(matching.prefix(30))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                header
                Picker("", selection: $showCaptures) {
                    Text(Copy.journalTabNotes).tag(false)
                    Text(Copy.journalTabCaptures).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                if showCaptures {
                    CaptureHistoryView(search: search)
                } else {
                composer
                if entries.isEmpty {
                    CalmEmptyState(icon: "waveform", title: Copy.journalNoEntries, message: Copy.journalEmptyHint)
                } else {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            SectionHeader(title: Format.when(day: group.day, time: nil) ?? Format.day(group.day))
                            ForEach(group.items) { entry in
                                JournalEntryRow(entry: entry, player: player, onDelete: { delete(entry) })
                            }
                        }
                    }
                }
                let checks = shownThoughtChecks
                if !checks.isEmpty {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        SectionHeader(title: Copy.journalThoughtChecks)
                        ForEach(checks) { check in
                            ThoughtCheckRow(entry: check, onDelete: { deleteThoughtCheck(check) })
                        }
                    }
                }
                }
            }
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .searchable(text: $search, placement: .toolbar, prompt: showCaptures ? Copy.capturesSearch : Copy.journalSearch)
        .sheet(isPresented: $showingRecorder) {
            JournalRecorderView()
        }
        .onDisappear { player.stop() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.journalTitle)
                    .font(DesignTokens.Typography.hero)
                Text(Copy.journalDump)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Button {
                player.stop()
                showingRecorder = true
            } label: {
                Label(Copy.journalRecord, systemImage: "mic.fill")
            }
            .buttonStyle(SoftButtonStyle())
        }
    }

    private var composer: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            TextField(Copy.journalTypePlaceholder, text: $typedNote, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .onSubmit(saveTyped)
            Button(Copy.journalSaveNote, action: saveTyped)
                .buttonStyle(SoftButtonStyle())
                .disabled(typedNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .glassCard(radius: DesignTokens.CornerRadius.md, padding: 12)
    }

    private func saveTyped() {
        let text = typedNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        modelContext.insert(JournalEntry(text: text))
        try? modelContext.save()
        typedNote = ""
    }

    private func delete(_ entry: JournalEntry) {
        if player.playingID == entry.id { player.stop() }
        JournalStorage.deleteAudio(named: entry.audioFileName)
        modelContext.delete(entry)
        try? modelContext.save()
    }

    private func deleteThoughtCheck(_ check: ThoughtCheckEntry) {
        modelContext.delete(check)
        try? modelContext.save()
    }
}

struct JournalDayGroup: Identifiable {
    let day: Date
    let items: [JournalEntry]
    var id: Date { day }
}

// MARK: - Row with playback

struct JournalEntryRow: View {
    let entry: JournalEntry
    @ObservedObject var player: JournalAudioPlayer
    let onDelete: () -> Void

    private var isThis: Bool { player.playingID == entry.id }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Text(Format.time(entry.timestamp))
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                if entry.audioFileName != nil && entry.transcribedOnDevice {
                    Label(Copy.journalOnDevice, systemImage: "lock.fill")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
                Spacer()
            }

            if !entry.text.isEmpty {
                Text(entry.text)
                    .font(DesignTokens.Typography.body)
                    .textSelection(.enabled)
            }

            if entry.audioFileName != nil {
                playbackBar
            }
        }
        .glassCard(radius: DesignTokens.CornerRadius.md, padding: 14)
        .contextMenu {
            Button(Copy.journalCopyText) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.text, forType: .string)
            }
            if let url = entry.audioURL {
                Button(Copy.journalShowAudio) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            Divider()
            Button(Copy.journalDelete, action: onDelete)
        }
    }

    private var playbackBar: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Button {
                player.toggle(id: entry.id, url: entry.audioURL)
            } label: {
                Image(systemName: isThis && player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(DesignTokens.Colors.accentGradient)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isThis && player.isPlaying ? Copy.journalPause : Copy.journalPlay)
            .disabled(entry.audioURL == nil)

            if isThis {
                Button { player.skip(by: -10) } label: { Image(systemName: "gobackward.10") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Copy.a11yBackTenSeconds)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Slider(value: Binding(
                    get: { player.progress },
                    set: { player.seek(to: $0) }
                ))
                .controlSize(.small)
                .tint(DesignTokens.Colors.accent)
                .accessibilityLabel(Copy.a11yPlaybackPosition)
                Text("\(Format.clock(player.currentTime)) / \(Format.clock(player.duration))")
                    .font(DesignTokens.Typography.caption.monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 4)
                Text(entry.audioURL == nil ? Copy.journalAudioMissing : Format.clock(entry.duration))
                    .font(DesignTokens.Typography.caption.monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
    }
}

// MARK: - Thought check row (read-only)

/// One saved thought check: when, what it was about, the worry, the kinder
/// version and the smallest step. Empty parts are left out.
struct ThoughtCheckRow: View {
    let entry: ThoughtCheckEntry
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: 6) {
                Text(Format.when(day: entry.createdAt, time: entry.createdAt) ?? Format.day(entry.createdAt))
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                if !entry.aboutWhat.isEmpty {
                    Text(entry.aboutWhat)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(1)
                }
                Spacer()
            }
            part(Copy.journalThoughtWorry, entry.worry)
            part(Copy.journalThoughtKinder, entry.kinderThought)
            part(Copy.journalThoughtStep, entry.smallestStep)
        }
        .glassCard(radius: DesignTokens.CornerRadius.md, padding: 14)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Copy.journalThoughtDelete, onDelete)
        .contextMenu {
            Button(Copy.journalThoughtDelete, action: onDelete)
        }
    }

    @ViewBuilder
    private func part(_ label: String, _ text: String) -> some View {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Text(trimmed)
                    .font(DesignTokens.Typography.body)
                    .textSelection(.enabled)
            }
        }
    }
}

// MARK: - Recorder

struct JournalRecorderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @StateObject private var speech = SpeechService()
    @State private var recordingURL: URL?
    @State private var startedAt: Date?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text(speech.isRecording ? Copy.journalRecording : Copy.journalReady)
                .font(DesignTokens.Typography.title2)

            ZStack {
                Circle()
                    .fill(DesignTokens.Colors.recording.opacity(speech.isRecording ? 0.15 : 0.06))
                    .frame(width: 140, height: 140)
                    .scaleEffect(DesignTokens.Animation.reduceMotion ? 1 : 1 + CGFloat(speech.level) * 0.3)
                    .animation(DesignTokens.Animation.easeOut(0.15), value: speech.level)
                Image(systemName: speech.isRecording ? "waveform" : "mic.fill")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(DesignTokens.Colors.recording)
                    .accessibilityHidden(true)
            }

            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Format.clock(startedAt.map { context.date.timeIntervalSince($0) } ?? 0))
                    .font(DesignTokens.Typography.timer)
                    .foregroundStyle(speech.isRecording ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textTertiary)
            }

            ScrollView {
                Text(speech.transcribedText.isEmpty ? (speech.isAvailable ? Copy.journalListening : Copy.journalNoTranscript) : speech.transcribedText)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 90)
            .glassCard(radius: DesignTokens.CornerRadius.md, padding: 12)

            if let problem {
                Text(problem)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.warm)
            }

            HStack(spacing: DesignTokens.Spacing.md) {
                Button(Copy.journalCancel) { cancel() }
                    .buttonStyle(SoftButtonStyle(tint: DesignTokens.Colors.textSecondary))
                    .keyboardShortcut(.cancelAction)
                Button(speech.isRecording ? Copy.journalStop : Copy.journalRecord) { toggle() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(width: 440)
        .task { await begin() }
    }

    private func begin() async {
        await speech.requestAccess()
        start()
    }

    private func toggle() {
        if speech.isRecording { finish() } else { start() }
    }

    private func start() {
        let url = JournalStorage.newRecordingURL()
        do {
            try speech.startRecording(writingTo: url)
            recordingURL = url
            startedAt = Date()
            problem = nil
        } catch {
            problem = Copy.journalMicProblem
        }
    }

    private func finish() {
        let length = speech.stopRecording()
        // Give the recognizer a moment to deliver its final words.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            let text = speech.transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
            let entry = JournalEntry(
                text: text,
                audioFileName: recordingURL?.lastPathComponent,
                duration: length,
                transcribedOnDevice: speech.isOnDevice && !text.isEmpty
            )
            modelContext.insert(entry)
            try? modelContext.save()
            dismiss()
        }
    }

    private func cancel() {
        speech.cancel()
        if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
        dismiss()
    }
}
