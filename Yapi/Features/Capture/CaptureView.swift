import SwiftUI
import SwiftData

/// Compact, hands-free capture bar (420 pt wide, one 48 pt line when empty).
///
/// Hands-free (default): ⌘⇧Space listens at once (on-device speech). After a
/// short pause it stops, splits the stretch into tasks at clear boundaries
/// ("and then", "also", lists, new sentences with their own action), parses
/// each one, saves them all and shows a short list that fades by itself.
///
/// Typing: type at any time (even while listening, or on the confirmation
/// to keep going). Return saves. Several tasks in one line work the same way.
///
/// Easy to leave: Esc, a click elsewhere, or ⌘⇧Space again closes at once,
/// with no question. Saved items stay saved. Unsaved words are parked for 15
/// minutes and offered (never auto-filled) in one dismissible line next time.
///
/// Repeating parts ("every morning eat almonds") become a Habit, not a task.
/// Nothing is ever sent anywhere. Saving never sends a message or email.
struct CaptureView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    @StateObject private var speech = SpeechService()
    @StateObject private var parser = ParserService()
    @ObservedObject private var composio = ComposioCalendarService.shared

    enum Mode: Equatable { case starting, listening, typing, understanding, saved }

    /// One saved task in this bar session (the confirmation list).
    struct SavedItem: Identifiable {
        let id: UUID
        var data: ParsedTaskData
        var segment: String
        /// Set when this part was a habit ("every morning eat almonds").
        var habitSchedule: String? = nil
        /// Set when this part changed an existing item ("I finished the Maggi").
        var actionIcon: String? = nil
        /// An action that found nothing to change.
        var actionMissed = false

        var isHabit: Bool { habitSchedule != nil }
        var isAction: Bool { actionIcon != nil }
    }

    /// A small action next to the calm note line.
    enum NoteAction { case openSpeechSettings }

    let startListening: Bool
    /// Prefill (yapi://type?text=…). Typing mode.
    var initialText: String = ""
    let onDismiss: () -> Void
    /// Reports the bar's size so the AppKit panel can hug it.
    var onSize: (CGSize) -> Void = { _ in }

    @State private var mode: Mode = .starting
    @State private var inputText = ""
    @State private var lastSpoken = ""
    @State private var liveCount = 1
    /// Single task being typed: editable chips.
    @State private var parsed: ParsedTaskData?
    /// Several tasks being typed: a short preview list.
    @State private var previews: [ParsedTaskData] = []
    @State private var userEdited = false
    /// He picked a folder on the chip; `folderGuess` is what the chip showed
    /// before his first pick (nil = Inbox). Teaches FolderLearning on save.
    @State private var folderPicked = false
    @State private var folderGuess: String?
    @State private var note: String?
    @State private var noteAction: NoteAction?
    @State private var batch: [SavedItem] = []
    @State private var recordIDs: [UUID] = []
    @State private var replacingTaskIDs: [UUID] = []
    @State private var spellFixID: UUID?
    @State private var spellHeard = ""
    @State private var spellText = ""
    @State private var hoveredItem: UUID?
    @State private var refineTask: Task<Void, Never>?
    @State private var listenTask: Task<Void, Never>?
    @State private var closeTask: Task<Void, Never>?
    @State private var hovering = false
    /// Words parked when the bar last closed unsaved (see CaptureDraft).
    @State private var draftOffer: String?
    /// Habit read of each typed part, in step with `previews` (nil = one-off).
    @State private var previewSchedules: [String?] = []
    @State private var habitPreview: HabitDraft?
    /// What a command part would do, in step with `previews` (nil = not a command).
    @State private var previewActions: [String?] = []
    @State private var actionPreview: String?
    /// Undo for actions on existing items, by SavedItem id.
    @State private var reverts: [UUID: () -> Void] = [:]
    /// Calendar helper (only when he turned it on in Settings). An explicit
    /// "add to calendar ..." shows the card; an event-like task offers it.
    @State private var eventProposal: EventProposal?
    @State private var eventOffer: EventProposal?
    @State private var eventCardKey = UUID()
    @State private var eventAdded = false
    @State private var eventDismissedText: String?
    @State private var sessionStart = Date()
    @FocusState private var inputFocused: Bool
    @FocusState private var spellFocused: Bool

    // Hands-free timing
    private let silenceAfterSpeech: TimeInterval = 1.4
    private let silenceBeforeSpeech: TimeInterval = 7
    private let maxListen: TimeInterval = 45
    private let handsFreeModelBudget: TimeInterval = 3.5
    private let confirmationSeconds: Double = 4
    private let maxPreviewRows = 4

    static let width: CGFloat = 420

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            mainRow
            if let draftOffer, mode != .saved, mode != .understanding, trimmed(inputText).isEmpty {
                draftRow(draftOffer)
            }
            if mode == .typing {
                if previews.count > 1 {
                    previewList
                } else if let eventProposal, composio.assistantEnabled, !trimmed(inputText).isEmpty {
                    EventConfirmCard(
                        proposal: eventProposal,
                        onSaveAsTask: saveEventAsTask,
                        onCancel: closeEventCard,
                        onAdded: { _ in eventAdded = true }
                    )
                    .id(eventCardKey)
                } else if let actionPreview, !trimmed(inputText).isEmpty {
                    actionLine(actionPreview, icon: "arrow.uturn.right.circle", dim: false)
                        .padding(.leading, 32)
                } else if let habitPreview, !trimmed(inputText).isEmpty {
                    habitLine(habitPreview)
                } else if let parsed, !trimmed(inputText).isEmpty {
                    editableChips(parsed)
                    if let eventOffer, composio.assistantEnabled {
                        Button {
                            eventProposal = eventOffer
                            eventCardKey = UUID()
                        } label: {
                            Label(Copy.eventOffer, systemImage: "calendar.badge.plus")
                                .font(.system(size: 11))
                                .foregroundStyle(DesignTokens.Colors.accent)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 32)
                    }
                }
            }
            if mode == .saved, !batch.isEmpty {
                savedList
                if spellFixID != nil { spellFixRow }
            }
            if let note, mode == .typing || mode == .starting {
                noteRow(note)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: Self.width, alignment: .leading)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: CaptureSizeKey.self, value: geo.size)
            }
        )
        .onPreferenceChange(CaptureSizeKey.self) { size in onSize(size) }
        .animation(DesignTokens.Animation.gentle, value: mode)
        .animation(DesignTokens.Animation.gentle, value: batch.count)
        .onHover { inside in
            hovering = inside
            if !inside, mode == .saved { scheduleAutoClose(after: 2) }
        }
        .onAppear {
            parser.prewarm()
            if initialText.isEmpty { draftOffer = CaptureDraft.recent() }
            if !initialText.isEmpty {
                inputText = initialText
                startTyping(note: nil)
            } else if startListening {
                beginListening()
            } else {
                startTyping(note: nil)
            }
            // Focus once the panel is key (it becomes key on the next turn).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { inputFocused = true }
        }
        .onDisappear(perform: tearDown)
        .onReceive(NotificationCenter.default.publisher(for: .yapiCaptureEscape)) { _ in escape() }
        .onReceive(NotificationCenter.default.publisher(for: .yapiCaptureDebugUndo)) { _ in if mode == .saved { undoAll() } }
        .onChange(of: speech.transcribedText) { _, text in
            guard mode == .listening, !text.isEmpty else { return }
            lastSpoken = text
            inputText = text
            liveCount = max(1, parser.segments(text).count)
        }
        .onChange(of: inputText) { _, newValue in
            switch mode {
            case .listening where newValue != lastSpoken:
                stopListeningForTyping()   // a key was pressed: typing takes over
            case .saved where !newValue.isEmpty:
                closeTask?.cancel()        // keep going: another line in the same stretch
                spellFixID = nil
                mode = .typing
                scheduleParse(newValue)
            case .typing:
                scheduleParse(newValue)
            default:
                break
            }
        }
    }

    // MARK: - Main row

    private var mainRow: some View {
        HStack(spacing: 8) {
            leadingIcon
                .frame(width: 24, height: 24)

            TextField(placeholder, text: $inputText)
                .textFieldStyle(.plain)
                .font(.system(size: 16, design: .rounded))
                .lineLimit(1)
                .focused($inputFocused)
                .disabled(mode == .understanding)
                .onSubmit(submit)
                .onKeyPress(.upArrow) { nudge(minutes: 15) }
                .onKeyPress(.downArrow) { nudge(minutes: -15) }

            trailing
        }
        .frame(minHeight: 28)
    }

    @ViewBuilder
    private var leadingIcon: some View {
        switch mode {
        case .listening:
            Button(action: stopListeningForTyping) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.recording.opacity(0.18))
                        .scaleEffect(DesignTokens.Animation.reduceMotion ? 1 : 1 + CGFloat(speech.level) * 0.35)
                        .animation(DesignTokens.Animation.reduceMotion ? nil : .easeOut(duration: 0.12), value: speech.level)
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.recording)
                }
            }
            .buttonStyle(.plain)
            .help(Copy.captureMicHelpListening)
            .accessibilityLabel(Copy.captureMicHelpListening)
        case .understanding, .starting:
            ProgressView().controlSize(.small)
        case .saved:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 17))
                .foregroundStyle(DesignTokens.Colors.success)
                .accessibilityLabel(Copy.captureSaved)
        case .typing:
            Button(action: { beginListening() }) {
                Image(systemName: "mic")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.accent)
            }
            .buttonStyle(.plain)
            .help(Copy.captureMicHelpTyping)
            .accessibilityLabel(Copy.captureMicHelpTyping)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch mode {
        case .saved:
            HStack(spacing: 2) {
                smallAction(Copy.captureSayMore, icon: "mic") { beginListening() }
                smallAction(batch.count > 1 ? Copy.captureUndoAll : Copy.captureUndo, icon: "arrow.uturn.backward") { undoAll() }
            }
        case .understanding:
            Image(systemName: parser.status.isAvailable ? "sparkles" : "bolt")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .accessibilityHidden(true)
        case .listening where liveCount > 1:
            countBadge(liveCount)
        case .typing where previews.count > 1:
            countBadge(previews.count)
        default:
            Text(Copy.captureEsc)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(DesignTokens.Colors.hairline))
        }
    }

    private func countBadge(_ n: Int) -> some View {
        Text(String(format: Copy.captureTaskCount, n))
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(DesignTokens.Colors.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(DesignTokens.Colors.accent.opacity(0.14), in: Capsule())
            .help(Copy.captureSplitHelp)
    }

    private var placeholder: String {
        switch mode {
        case .listening, .starting:
            let code = speech.locale.language.languageCode?.identifier ?? "en"
            return code == "en" ? Copy.captureListening : String(format: Copy.captureListeningIn, SpeechService.displayName(speech.locale))
        case .understanding:
            return Copy.captureUnderstanding
        case .saved:
            return batch.count > 1 ? String(format: Copy.captureSavedManyKeepGoing, batch.count) : Copy.captureSavedKeepGoing
        case .typing:
            return Copy.captureTypePlaceholder
        }
    }

    // MARK: - Note (voice off, didn't catch that)

    private func noteRow(_ text: String) -> some View {
        HStack(spacing: 6) {
            Text(text)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if noteAction == .openSpeechSettings {
                Button(Copy.captureOpenSettings) { openSpeechSettings() }
                    .buttonStyle(.plain)
                    .font(DesignTokens.Typography.captionBold)
                    .foregroundStyle(DesignTokens.Colors.accent)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 32)
    }

    private func openSpeechSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Typing preview (several tasks)

    private var previewList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(previews.prefix(maxPreviewRows).enumerated()), id: \.offset) { index, data in
                if index < previewActions.count, let action = previewActions[index] {
                    actionLine(action, icon: "arrow.uturn.right.circle", dim: false)
                } else {
                    taskLine(data, trailingWhen: true, schedule: index < previewSchedules.count ? previewSchedules[index] : nil)
                }
            }
            if previews.count > maxPreviewRows {
                Text(String(format: Copy.captureMoreTasks, previews.count - maxPreviewRows))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    /// One compact line: folder dot, title, folder name, time only if said.
    private func taskLine(_ data: ParsedTaskData, trailingWhen: Bool, schedule: String? = nil) -> some View {
        let folder = data.inferredFolder ?? Folder.inboxName
        return HStack(spacing: 6) {
            if schedule != nil {
                Image(systemName: "repeat")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.success)
                    .frame(width: 6, height: 6)
                    .accessibilityLabel(Copy.a11yHabit)
            } else {
                Circle()
                    .fill(DesignTokens.Colors.folder(folder))
                    .frame(width: 6, height: 6)
            }
            Text(data.title)
                .font(.system(size: 12.5, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            if trailingWhen {
                if let schedule {
                    ChipView(text: schedule, icon: "repeat", color: DesignTokens.Colors.success, compact: true)
                } else {
                    whenAndFolder(data, folder: folder)
                }
            }
        }
        .frame(height: 18)
    }

    @ViewBuilder
    private func whenAndFolder(_ data: ParsedTaskData, folder: String) -> some View {
        if let when = Format.when(day: data.scheduledDate, time: data.scheduledTime) {
            ChipView(text: when, icon: "clock", color: DesignTokens.Colors.accent, compact: true)
        }
        Text(folder)
            .font(.system(size: 10.5, design: .rounded))
            .foregroundStyle(DesignTokens.Colors.textTertiary)
            .lineLimit(1)
    }

    /// One typed habit: title and its schedule in words. Nothing to pick:
    /// times come only from what he typed, editable later in Calendar.
    private func habitLine(_ habit: HabitDraft) -> some View {
        HStack(spacing: 5) {
            ChipView(text: habit.recurrence.describe(), icon: "repeat", color: DesignTokens.Colors.success, compact: true)
            Text(habit.title)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    /// A change to something that already exists ("Done: Cook Maggi").
    private func actionLine(_ text: String, icon: String, dim: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(dim ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.success)
                .frame(width: 12)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12.5, design: .rounded))
                .foregroundStyle(dim ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
        }
        .frame(height: 18)
    }

    /// Up / Down in the bar: move a time he already said by 15 minutes.
    /// Does nothing (and lets the field have the key) when no time was said.
    private func nudge(minutes: Int) -> KeyPress.Result {
        guard mode == .typing, previews.count <= 1, let current = parsed, let time = current.scheduledTime else { return .ignored }
        let moved = time.addingTimeInterval(TimeInterval(minutes * 60))
        edit { d in
            d.scheduledTime = moved
            d.scheduledDate = Calendar.current.startOfDay(for: moved)
        }
        return .handled
    }

    // MARK: - Easy to leave: words from last time

    private func draftRow(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.uturn.left")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .accessibilityHidden(true)
            Text(String(format: Copy.draftOffer, text))
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button(Copy.draftRestore) { restoreDraft(text) }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.accent)
            smallAction(Copy.draftDismiss, icon: "xmark") { dismissDraft() }
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    private func restoreDraft(_ text: String) {
        CaptureDraft.clear()
        draftOffer = nil
        if mode == .listening || mode == .starting { stopListeningForTyping() }
        mode = .typing
        inputText = text
        inputFocused = true
        scheduleParse(text)
    }

    private func dismissDraft() {
        CaptureDraft.clear()
        draftOffer = nil
    }

    // MARK: - Confirmation list

    private var savedList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(batch) { item in
                HStack(spacing: 6) {
                    if let icon = item.actionIcon {
                        actionLine(item.data.title, icon: icon, dim: item.actionMissed)
                    } else {
                        taskLine(item.data, trailingWhen: hoveredItem != item.id, schedule: item.habitSchedule)
                    }
                    if hoveredItem == item.id {
                        if item.isAction {
                            if item.actionMissed {
                                smallAction(Copy.actionSaveAsTask, icon: "plus") { saveMissedAsTask(item) }
                            }
                        } else {
                            if let person = item.data.people.first {
                                smallAction(Copy.captureFixSpelling, icon: "textformat.abc") { startSpellFix(item, person: person) }
                            }
                            if !item.isHabit {
                                smallAction(Copy.captureLater, icon: "arrow.turn.down.right") { laterItem(item) }
                            }
                            smallAction(Copy.captureEdit, icon: "pencil") { editItem(item) }
                        }
                        smallAction(Copy.captureDrop, icon: "xmark") { dropItem(item) }
                    }
                }
                .contentShape(Rectangle())
                .onHover { inside in hoveredItem = inside ? item.id : (hoveredItem == item.id ? nil : hoveredItem) }
            }
            if batch.count == 1, let only = batch.first, !only.data.people.isEmpty || only.data.durationWasStated {
                HStack(spacing: 5) {
                    if only.data.durationWasStated {
                        ChipView(text: Format.minutes(only.data.duration), icon: "hourglass", color: DesignTokens.Colors.warm, compact: true)
                    }
                    ForEach(only.data.people.prefix(2), id: \.self) { person in
                        ChipView(text: person, icon: "person.fill", color: DesignTokens.Colors.friends, compact: true)
                    }
                }
                .padding(.leading, 12)
            }
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    private var spellFixRow: some View {
        HStack(spacing: 6) {
            Text(spellHeard)
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .strikethrough(true, color: DesignTokens.Colors.textTertiary)
            Image(systemName: "arrow.right")
                .font(.system(size: 9))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .accessibilityHidden(true)
            TextField(Copy.captureSpellPlaceholder, text: $spellText)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .rounded))
                .focused($spellFocused)
                .onSubmit(applySpellFix)
            smallAction(Copy.captureSpellSave, icon: "checkmark") { applySpellFix() }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
        .padding(.leading, 32)
    }

    private func smallAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 20, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .help(title)
        .accessibilityLabel(title)
    }

    // MARK: - Editable chips (one task)

    private func editableChips(_ data: ParsedTaskData) -> some View {
        HStack(spacing: 5) {
            folderChip(data)
            whenChip(data)
            if data.durationWasStated { durationChip(data) }
            ForEach(data.people, id: \.self) { person in
                ChipView(text: person, icon: "person.fill", color: DesignTokens.Colors.friends, onRemove: {
                    edit { d in d.people.removeAll { name in name == person } }
                }, compact: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 32)
        .transition(.opacity)
    }

    private func folderChip(_ data: ParsedTaskData) -> some View {
        let name = data.inferredFolder ?? Folder.inboxName
        return Menu {
            ForEach(folders) { folder in
                Button(folder.name) { pickFolder(folder.name) }
            }
        } label: {
            ChipView(text: name, icon: DesignTokens.Colors.folderIcon(name), color: DesignTokens.Colors.folder(name), compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    /// Shows the time if one was said; otherwise a quiet "Any time" that
    /// offers Later today / This evening / Tomorrow right where he is.
    private func whenChip(_ data: ParsedTaskData) -> some View {
        let label = Format.when(day: data.scheduledDate, time: data.scheduledTime)
        return Menu {
            Button(Copy.pickInAnHour) { setInAnHour() }
            Button(Copy.pickTodayEvening) { setWhen(dayOffset: 0, hour: 18) }
            Button(Copy.pickTomorrowMorning) { setWhen(dayOffset: 1, hour: 9) }
            Button(Copy.pickTomorrow) { setWhen(dayOffset: 1, hour: nil) }
            Button(Copy.pickThisWeekend) { setWeekend() }
            Divider()
            Button(Copy.pickNoTime) { edit { d in d.scheduledDate = nil; d.scheduledTime = nil } }
        } label: {
            ChipView(text: label ?? Copy.captureNoTime, icon: "clock",
                     color: label == nil ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.accent, compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func durationChip(_ data: ParsedTaskData) -> some View {
        Menu {
            ForEach([10, 15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                Button(Format.minutes(TimeInterval(minutes * 60))) {
                    edit { d in
                        d.duration = TimeInterval(minutes * 60)
                        d.durationWasStated = true
                    }
                }
            }
        } label: {
            ChipView(text: Format.minutes(data.duration), icon: "hourglass", color: DesignTokens.Colors.warm, compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Hands-free

    private func beginListening() {
        listenTask?.cancel()
        closeTask?.cancel()
        refineTask?.cancel()
        note = nil
        noteAction = nil
        spellFixID = nil
        lastSpoken = ""
        inputText = ""
        liveCount = 1
        parsed = nil
        previews = []
        userEdited = false
        folderPicked = false
        mode = .starting
        speech.contextualHints = speechHints()
        listenTask = Task { @MainActor in
            // A first-run permission prompt takes focus; don't treat it as "clicked away".
            CaptureBarState.holdOpen = true
            let access = await speech.ensureAccess()
            CaptureBarState.holdOpen = false
            guard !Task.isCancelled else { return }
            switch access {
            case .ready:
                do {
                    try speech.startRecording()
                    mode = .listening
                    inputFocused = true
                    await watchForSilence()
                } catch {
                    startTyping(note: Copy.captureVoiceMicProblem)
                }
            case .denied:
                startTyping(note: Copy.captureVoiceOff, action: .openSpeechSettings)
            case .noOnDevice:
                startTyping(note: Copy.captureVoiceNoOnDevice)
            }
        }
    }

    private func watchForSilence() async {
        let started = Date()
        while !Task.isCancelled, mode == .listening {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, mode == .listening else { return }
            let now = Date()
            if let heard = speech.lastHeardAt {
                if now.timeIntervalSince(heard) >= silenceAfterSpeech || now.timeIntervalSince(started) >= maxListen {
                    await finishListening()
                    return
                }
            } else if now.timeIntervalSince(started) >= silenceBeforeSpeech {
                speech.cancel()
                startTyping(note: Copy.captureDidntCatch)
                return
            }
        }
    }

    private func finishListening() async {
        speech.stopRecording()
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled, mode == .listening else { return }
        let heard = trimmed(inputText)
        guard !heard.isEmpty else {
            startTyping(note: Copy.captureDidntCatch)
            return
        }
        mode = .understanding
        let parts = parser.segments(heard)
        let bases = parts.map { parser.quickParse($0) }
        let results = await parser.refineMany(parts, bases: bases, budget: handsFreeModelBudget)
        guard !Task.isCancelled, mode == .understanding else { return }
        saveAll(results, parts: parts, heard: heard, spoken: true, edited: false)
    }

    private func stopListeningForTyping() {
        guard mode == .listening || mode == .starting else { return }
        listenTask?.cancel()
        speech.cancel()
        startTyping(note: nil)
    }

    private func startTyping(note: String?, action: NoteAction? = nil) {
        self.note = note
        self.noteAction = action
        mode = .typing
        inputFocused = true
        scheduleParse(inputText)
    }

    private func speechHints() -> [String] {
        var hints = SpellingCorrections.speechHints(SpellingCorrections.load())
        let people = (try? modelContext.fetch(FetchDescriptor<Person>())) ?? []
        hints.append(contentsOf: people.map(\.name))
        return Array(Set(hints)).sorted()
    }

    // MARK: - Typing

    private func submit() {
        switch mode {
        case .listening:
            listenTask?.cancel()
            listenTask = Task { @MainActor in await finishListening() }
        case .typing:
            let heard = trimmed(inputText)
            guard !heard.isEmpty else { return }
            if eventProposal != nil, composio.assistantEnabled {
                // Events are only ever created by clicking Add on the card.
                note = Copy.eventCardClickHint
                return
            }
            refineTask?.cancel()
            let parts = parser.segments(heard)
            if parts.count > 1 {
                let datas = previews.count == parts.count ? previews : parts.map { parser.quickParse($0) }
                saveAll(datas, parts: parts, heard: heard, spoken: false, edited: false)
            } else {
                let text = parts.first ?? heard
                saveAll([parsed ?? parser.quickParse(text)], parts: [text], heard: heard, spoken: false, edited: userEdited)
            }
        case .saved:
            onDismiss() // Return on an empty confirmation: done.
        default:
            break
        }
    }

    private func scheduleParse(_ raw: String) {
        refineTask?.cancel()
        guard !trimmed(raw).isEmpty else {
            parsed = nil
            previews = []
            previewSchedules = []
            previewActions = []
            habitPreview = nil
            actionPreview = nil
            userEdited = false
            folderPicked = false
            return
        }
        let parts = parser.segments(raw)
        if parts.count > 1 {
            previews = parts.map { parser.quickParse($0) }
            previewSchedules = parts.map { part in HabitParser.parse(part)?.recurrence.describe() }
            previewActions = parts.map { part in CaptureCommand.parse(part).map { CaptureActions.preview($0, context: modelContext) } }
            habitPreview = nil
            actionPreview = nil
            parsed = nil
            userEdited = false
            folderPicked = false
            return
        }
        previews = []
        previewSchedules = []
        previewActions = []
        let text = parts.first ?? raw
        eventOffer = nil
        if composio.assistantEnabled, eventDismissedText != raw,
           let body = EventProposalParser.explicitIntent(text),
           let proposal = EventProposalParser.parse(body) {
            if eventProposal != proposal {
                eventProposal = proposal
                eventCardKey = UUID()
            }
            actionPreview = nil
            habitPreview = nil
            parsed = nil
            refineEvent(body, base: proposal, raw: raw)
            return
        }
        eventProposal = nil
        actionPreview = CaptureCommand.parse(text).map { CaptureActions.preview($0, context: modelContext) }
        if actionPreview != nil {
            habitPreview = nil
            refineTask = nil
            parsed = nil
            return
        }
        habitPreview = HabitParser.parse(text)
        if habitPreview != nil {
            refineTask = nil
            parsed = nil
            return
        }
        let quick = parser.quickParse(text)
        if composio.assistantEnabled, EventProposalParser.looksLikeEvent(text) {
            eventOffer = EventProposalParser.parse(text)
        }
        if !userEdited { parsed = quick } else if var current = parsed {
            current.title = quick.title
            parsed = current
        }
        guard parser.status.isAvailable, !userEdited else { return }
        refineTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled else { return }
            let refined = await parser.refine(text, base: quick)
            guard !Task.isCancelled, !userEdited, raw == inputText, mode == .typing else { return }
            parsed = refined
        }
    }

    // MARK: - Calendar helper

    /// The on-device model (when on and available) may improve the title, and
    /// fill a time the rules could not find. It never invents a time that was
    /// not said: a refined time is only used when the text mentions one.
    private func refineEvent(_ body: String, base: EventProposal, raw: String) {
        refineTask?.cancel()
        guard parser.status.isAvailable else { return }
        refineTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled else { return }
            let rules = parser.quickParse(body)
            let refined = await parser.refine(body, base: rules)
            guard !Task.isCancelled, raw == inputText, mode == .typing, var current = eventProposal else { return }
            if refined.source == .onDevice,
               TextRules.acceptsModelTitle(refined.title, rulesTitle: rules.title, people: refined.people) {
                current.title = refined.title
            }
            if !current.timeWasStated, TextRules.mentionsTime(body), let t = refined.scheduledTime {
                current.start = t
                current.timeWasStated = true
            }
            if current != eventProposal {
                eventProposal = current
                eventCardKey = UUID()
            }
        }
    }

    private func saveEventAsTask() {
        let raw = inputText
        let body = EventProposalParser.explicitIntent(raw) ?? raw
        eventDismissedText = raw
        eventProposal = nil
        refineTask?.cancel()
        saveAll([parser.quickParse(body)], parts: [body], heard: body, spoken: false, edited: false)
    }

    private func closeEventCard() {
        if eventAdded {
            eventAdded = false
            eventProposal = nil
            inputText = ""
            onDismiss()
            return
        }
        eventDismissedText = inputText
        eventProposal = nil
        scheduleParse(inputText)
    }

    /// A folder from the chip. Remembers the guess it replaced, so saving can
    /// teach the folder guess (FolderLearning) when the two differ.
    private func pickFolder(_ name: String) {
        guard let current = parsed else { return }
        if !folderPicked {
            folderGuess = current.inferredFolder
            folderPicked = true
        }
        edit { d in d.inferredFolder = name == Folder.inboxName ? nil : name }
    }

    private func edit(_ change: (inout ParsedTaskData) -> Void) {
        guard var current = parsed else { return }
        change(&current)
        current.source = .user
        parsed = current
        userEdited = true
        refineTask?.cancel()
    }

    private func setWhen(dayOffset: Int, hour: Int?) {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())) ?? Date()
        let time = hour.flatMap { h in cal.date(bySettingHour: h, minute: 0, second: 0, of: day) }
        edit { d in
            d.scheduledDate = day
            d.scheduledTime = time
        }
    }

    private func setInAnHour() {
        let cal = Calendar.current
        // Next round quarter hour, about an hour from now.
        let target = Date().addingTimeInterval(3600)
        let minute = cal.component(.minute, from: target)
        let rounded = cal.date(byAdding: .minute, value: (15 - minute % 15) % 15, to: target) ?? target
        let clean = cal.date(bySetting: .second, value: 0, of: rounded) ?? rounded
        edit { d in
            d.scheduledTime = clean
            d.scheduledDate = cal.startOfDay(for: clean)
        }
    }

    private func setWeekend() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 = Sunday, 7 = Saturday
        let offset = weekday == 7 || weekday == 1 ? 0 : 7 - weekday
        setWhen(dayOffset: offset, hour: 11)
    }

    // MARK: - Saving

    private func saveAll(_ datas: [ParsedTaskData], parts: [String], heard: String, spoken: Bool, edited: Bool, plainTasks: Bool = false) {
        if speech.isRecording { speech.cancel() }
        for id in replacingTaskIDs { deleteTask(id: id) }
        replacingTaskIDs = []

        // He changed the folder chip away from the guess: the title's words
        // learn where this kind of task goes (only on this Mac).
        if edited, folderPicked, datas.count == 1, let data = datas.first {
            let segment = parts.first ?? heard
            FolderLearning.learn(title: data.title.isEmpty ? segment : data.title, chosen: data.inferredFolder,
                                 guessed: folderGuess, folders: FolderCatalog.current)
        }

        var newIDs: [UUID] = []
        var madeHabit = false
        for (i, data) in datas.enumerated() {
            let segment = i < parts.count ? parts[i] : heard
            // Talking about something that exists changes it; nothing new is made.
            if !plainTasks, let command = CaptureCommand.parse(segment) {
                let outcome = CaptureActions.apply(command, context: modelContext)
                let id = UUID()
                var shown = data
                shown.title = outcome.label
                shown.people = []
                batch.append(SavedItem(id: id, data: shown, segment: segment, actionIcon: outcome.icon, actionMissed: outcome.revert == nil))
                if let revert = outcome.revert { reverts[id] = revert }
                continue
            }
            // A repeating part becomes one Habit (a rule), not a pile of tasks.
            if !plainTasks, let draft = HabitParser.parse(segment) {
                let habit = Habit(title: draft.title, rawInput: segment, recurrence: draft.recurrence, folderName: data.inferredFolder)
                modelContext.insert(habit)
                newIDs.append(habit.id)
                var shown = data
                shown.title = draft.title
                shown.scheduledDate = nil
                shown.scheduledTime = nil
                shown.people = []
                shown.durationWasStated = false
                batch.append(SavedItem(id: habit.id, data: shown, segment: segment, habitSchedule: habit.schedule))
                madeHabit = true
                continue
            }
            let task = TaskItem(
                title: data.title.isEmpty ? segment : data.title,
                rawInput: segment,
                scheduledDate: data.scheduledDate,
                scheduledTime: data.scheduledTime,
                duration: data.duration,
                inferredFolder: data.inferredFolder
            )
            task.durationWasStated = data.durationWasStated
            // Quiet reminder only for a time he said, asked for, or picked.
            let asked = segment.range(of: "remind", options: .caseInsensitive) != nil
            task.remindMe = data.scheduledTime != nil && (TextRules.hasClockTime(segment) || asked || edited)
            task.parsedBy = data.source.rawValue
            task.userEditedFields = edited
            modelContext.insert(task)
            attachPeople(data.people, to: task, from: segment)
            NotificationService.shared.scheduleReminders(for: task)
            newIDs.append(task.id)
            batch.append(SavedItem(id: task.id, data: data, segment: segment))

            // AI never blocks saving: finish in the background if it wasn't done.
            if !edited, data.source != .onDevice, parser.status.isAvailable, ParserService.looksLatin(segment) {
                refineSavedTask(task, text: segment, base: data)
            }
        }

        let record = newIDs.isEmpty && !batch.contains(where: { $0.isAction }) ? nil : CaptureRecord(
            heardText: heard,
            text: parser.corrected(heard),
            spoken: spoken,
            languageCode: spoken ? speech.locale.identifier : "",
            taskIDs: newIDs
        )
        if let record {
            modelContext.insert(record)
            recordIDs.append(record.id)
        }
        try? modelContext.save()
        // A saved capture is a visit (the bar is often the only way in).
        AppState.shared.noteEngagement()
        CaptureDraft.clear()
        draftOffer = nil
        if madeHabit { HabitReminderScheduler.shared.refresh() }

        note = nil
        noteAction = nil
        previews = []
        previewSchedules = []
        previewActions = []
        habitPreview = nil
        actionPreview = nil
        parsed = nil
        userEdited = false
        folderPicked = false
        syncRecent()
        mode = .saved
        inputText = ""
        inputFocused = true
        scheduleAutoClose(after: confirmationSeconds)
    }

    private func scheduleAutoClose(after seconds: Double) {
        closeTask?.cancel()
        closeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, mode == .saved, !hovering, spellFixID == nil, inputText.isEmpty else { return }
            onDismiss()
        }
    }

    private func editItem(_ item: SavedItem) {
        closeTask?.cancel()
        batch.removeAll { $0.id == item.id }
        if item.isAction {
            reverts.removeValue(forKey: item.id)?()
            try? modelContext.save()
        } else {
            replacingTaskIDs.append(item.id)
        }
        syncRecent()
        inputText = item.segment
        userEdited = false
        folderPicked = false
        startTyping(note: nil)
    }

    private func dropItem(_ item: SavedItem) {
        if item.isAction {
            reverts.removeValue(forKey: item.id)?()
            try? modelContext.save()
        } else {
            deleteTask(id: item.id)
        }
        batch.removeAll { $0.id == item.id }
        syncRecent()
        if batch.isEmpty { onDismiss() } else { scheduleAutoClose(after: confirmationSeconds) }
    }

    /// Same path as the menu bar's "Undo last capture", so both behave alike.
    private func undoAll() {
        closeTask?.cancel()
        syncRecent()
        RecentCapture.shared.undo(context: modelContext)
        batch = []
        recordIDs = []
        reverts = [:]
        onDismiss()
    }

    /// Keeps the menu bar's "Undo last capture" in step with this bar.
    private func syncRecent() {
        guard !batch.isEmpty else {
            RecentCapture.shared.set(nil)
            return
        }
        let titles = batch.map(\.data.title)
        RecentCapture.shared.set(RecentCapture.Entry(
            summary: titles.joined(separator: ", "),
            taskIDs: batch.filter { !$0.isHabit && !$0.isAction }.map(\.id),
            habitIDs: batch.filter(\.isHabit).map(\.id),
            recordIDs: recordIDs,
            segments: batch.map(\.segment),
            reverts: batch.compactMap { reverts[$0.id] },
            sessionStart: sessionStart,
            savedAt: Date()
        ))
    }

    /// "Nothing open matches" → he meant a new task after all.
    private func saveMissedAsTask(_ item: SavedItem) {
        closeTask?.cancel()
        batch.removeAll { $0.id == item.id }
        let data = parser.quickParse(item.segment)
        saveAll([data], parts: [item.segment], heard: item.segment, spoken: false, edited: false, plainTasks: true)
    }

    /// The bar's own "Tomorrow" for a just-saved task, like the menu bar's Later.
    private func laterItem(_ item: SavedItem) {
        closeTask?.cancel()
        let id = item.id
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        guard let task = try? modelContext.fetch(descriptor).first else { return }
        task.moveToTomorrow()
        NotificationService.shared.scheduleReminders(for: task)
        try? modelContext.save()
        if let index = batch.firstIndex(where: { $0.id == id }) {
            batch[index].data.scheduledDate = task.scheduledDate
            batch[index].data.scheduledTime = task.scheduledTime
        }
        syncRecent()
        scheduleAutoClose(after: confirmationSeconds)
    }

    /// Removes one just-saved task or habit, plus any person first named by
    /// it in this session who now has no tasks (no orphans from a test).
    private func deleteTask(id: UUID) {
        RecentCapture.remove(taskIDs: [id], habitIDs: [id], recordIDs: [], segments: batch.map(\.segment),
                             since: sessionStart, context: modelContext)
        // Keep this session's history honest.
        for recordID in recordIDs {
            let rd = FetchDescriptor<CaptureRecord>(predicate: #Predicate { $0.id == recordID })
            if let record = try? modelContext.fetch(rd).first, record.taskIDs.contains(id) {
                record.taskIDs = record.taskIDs.filter { $0 != id }
            }
        }
        try? modelContext.save()
    }

    // MARK: - Spelled your way

    private func startSpellFix(_ item: SavedItem, person: String) {
        closeTask?.cancel()
        spellFixID = item.id
        spellHeard = person
        spellText = person
        DispatchQueue.main.async { spellFocused = true }
    }

    /// Saves "heard → written" for next time and fixes this task now.
    /// Word by word when the word count matches ("Mala" → "Malla"), so the
    /// correction also helps other names; the whole phrase otherwise.
    private func applySpellFix() {
        guard let id = spellFixID else { return }
        let written = spellText.trimmingCharacters(in: .whitespacesAndNewlines)
        let heard = spellHeard
        spellFixID = nil
        guard !written.isEmpty, written != heard else { scheduleAutoClose(after: confirmationSeconds); return }

        let hw = heard.split(separator: " ").map(String.init)
        let ww = written.split(separator: " ").map(String.init)
        var pairs: [SpellingCorrection] = []
        if hw.count == ww.count {
            for (h, w) in zip(hw, ww) where h != w { pairs.append(SpellingCorrection(heard: h, written: w)) }
        } else {
            pairs.append(SpellingCorrection(heard: heard, written: written))
        }
        for pair in pairs { SpellingCorrections.add(heard: pair.heard, written: pair.written) }

        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        if let task = try? modelContext.fetch(descriptor).first {
            task.title = SpellingCorrections.apply(pairs, to: task.title)
            task.rawInput = SpellingCorrections.apply(pairs, to: task.rawInput)
            for person in task.people {
                person.name = SpellingCorrections.apply(pairs, to: person.name)
            }
            try? modelContext.save()
        }
        if let index = batch.firstIndex(where: { $0.id == id }) {
            batch[index].data.title = SpellingCorrections.apply(pairs, to: batch[index].data.title)
            batch[index].data.people = batch[index].data.people.map { SpellingCorrections.apply(pairs, to: $0) }
            batch[index].segment = SpellingCorrections.apply(pairs, to: batch[index].segment)
        }
        inputFocused = true
        scheduleAutoClose(after: confirmationSeconds)
    }

    // MARK: - Esc / teardown

    private func escape() {
        if spellFixID != nil {
            spellFixID = nil
            inputFocused = true
            scheduleAutoClose(after: confirmationSeconds)
            return
        }
        cancelAndClose()
    }

    private func cancelAndClose() {
        listenTask?.cancel()
        refineTask?.cancel()
        speech.cancel()
        onDismiss()
    }

    /// Closing never asks anything. Unsaved words are parked quietly and
    /// offered (not filled in) next time. While editing a saved item, the
    /// saved one stays, so nothing is parked (no duplicate later).
    private func tearDown() {
        let leftover = trimmed(inputText)
        if !leftover.isEmpty, replacingTaskIDs.isEmpty {
            CaptureDraft.park(leftover)
        }
        listenTask?.cancel()
        refineTask?.cancel()
        closeTask?.cancel()
        speech.cancel()
    }

    private func attachPeople(_ names: [String], to task: TaskItem, from text: String) {
        let existing = (try? modelContext.fetch(FetchDescriptor<Person>())) ?? []
        for name in names {
            if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                if !task.people.contains(where: { $0.id == match.id }) { task.people.append(match) }
            } else {
                let person = Person(name: name, extractedFrom: text)
                modelContext.insert(person)
                task.people.append(person)
            }
        }
    }

    /// Runs after the panel may be gone; uses the shared container directly.
    /// Never touches the duration and only adds people written in the input.
    private func refineSavedTask(_ task: TaskItem, text: String, base: ParsedTaskData) {
        let taskID = task.id
        let parser = self.parser
        Task { @MainActor in
            let refined = await parser.refine(text, base: base)
            guard refined.source == .onDevice else { return }
            let context = ModelStore.shared.mainContext
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == taskID })
            guard let saved = try? context.fetch(descriptor).first, !saved.userEditedFields else { return }
            saved.title = refined.title
            saved.inferredFolder = refined.inferredFolder
            if saved.scheduledDate == nil && saved.scheduledTime == nil {
                saved.scheduledDate = refined.scheduledDate
                saved.scheduledTime = refined.scheduledTime
            }
            saved.parsedBy = ParseSource.onDevice.rawValue
            let known = Set(saved.people.map { $0.name.lowercased() })
            let existing = (try? context.fetch(FetchDescriptor<Person>())) ?? []
            for name in refined.people where !known.contains(name.lowercased()) {
                if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    saved.people.append(match)
                } else {
                    let person = Person(name: name, extractedFrom: text)
                    context.insert(person)
                    saved.people.append(person)
                }
            }
            try? context.save()
            NotificationService.shared.scheduleReminders(for: saved)
        }
    }

    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Shared with AppDelegate: while true, losing focus (a system permission
/// prompt) does not close the bar.
enum CaptureBarState {
    static var holdOpen = false
    /// True while a chip menu is open (see AppDelegate.watchMenus).
    static var menuOpen = false
}

private struct CaptureSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}
