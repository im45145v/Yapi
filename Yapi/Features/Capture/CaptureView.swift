import SwiftUI
import SwiftData

/// Compact, hands-free capture bar (about 420 × 48 pt, Spotlight-sized).
///
/// Hands-free path (default):
///   ⌘⇧Space → listens at once (on-device speech) → you talk → after a short
///   silence it stops, understands (on-device model, capped at a few seconds,
///   rules otherwise) and saves → a one-line confirmation fades out by itself.
///   Esc or ⌘⇧Space again cancels at any point before saving.
///
/// Typing path: start typing at any time (even while listening) and the bar
/// becomes a plain field; Return saves. If speech isn't allowed, it opens in
/// this mode with one calm line saying why.
///
/// Nothing is ever sent anywhere. Saving a task never sends a message or email.
struct CaptureView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    @StateObject private var speech = SpeechService()
    @StateObject private var parser = ParserService()

    enum Mode: Equatable { case starting, listening, typing, understanding, saved }

    /// True: open listening (hotkey default). False: open as a typed field.
    let startListening: Bool
    let onDismiss: () -> Void
    /// Reports the bar's size so the AppKit panel can hug it.
    var onSize: (CGSize) -> Void = { _ in }

    @State private var mode: Mode = .starting
    @State private var inputText = ""
    /// The last transcript we put in the field. A difference means the person typed.
    @State private var lastSpoken = ""
    @State private var parsed: ParsedTaskData?
    @State private var userEdited = false
    @State private var note: String?
    @State private var saved: ParsedTaskData?
    @State private var savedTaskID: UUID?
    @State private var savedText = ""
    /// When editing a just-saved task, the new save replaces it.
    @State private var replacingTaskID: UUID?
    @State private var refineTask: Task<Void, Never>?
    @State private var listenTask: Task<Void, Never>?
    @State private var closeTask: Task<Void, Never>?
    @State private var hovering = false
    @FocusState private var inputFocused: Bool

    // Hands-free timing
    private let silenceAfterSpeech: TimeInterval = 1.4
    private let silenceBeforeSpeech: TimeInterval = 7
    private let maxListen: TimeInterval = 30
    private let handsFreeModelCap: TimeInterval = 3.5
    private let confirmationSeconds: Double = 4

    static let width: CGFloat = 420

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            mainRow
            if mode == .saved, let saved {
                savedRow(saved)
            } else if mode == .typing, let parsed, !trimmed(inputText).isEmpty {
                editableChips(parsed)
            }
            if let note, mode == .typing || mode == .starting {
                Text(note)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 32)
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
        .onHover { inside in
            hovering = inside
            if !inside, mode == .saved { scheduleAutoClose(after: 2) }
        }
        .onAppear {
            parser.prewarm()
            if startListening { beginListening() } else { startTyping(note: nil) }
        }
        .onDisappear(perform: tearDown)
        .onExitCommand { cancelAndClose() }
        .onChange(of: speech.transcribedText) { _, text in
            guard mode == .listening, !text.isEmpty else { return }
            lastSpoken = text
            inputText = text
        }
        .onChange(of: inputText) { _, newValue in
            if mode == .listening, newValue != lastSpoken {
                // A key was pressed: hand the field over to typing.
                stopListeningForTyping()
            }
            if mode == .typing { scheduleParse(newValue) }
        }
    }

    // MARK: - Rows

    private var mainRow: some View {
        HStack(spacing: 8) {
            leadingIcon
                .frame(width: 24, height: 24)

            if mode == .saved, let saved {
                Text(saved.title)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(placeholder, text: $inputText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, design: .rounded))
                    .lineLimit(1)
                    .focused($inputFocused)
                    .disabled(mode == .understanding)
                    .onSubmit(submit)
            }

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
                        .scaleEffect(1 + CGFloat(speech.level) * 0.35)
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
            EmptyView()
        case .understanding:
            Image(systemName: parser.status.isAvailable ? "sparkles" : "bolt")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
        default:
            Text(Copy.captureEsc)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(DesignTokens.Colors.hairline))
        }
    }

    private var placeholder: String {
        switch mode {
        case .listening, .starting: return Copy.captureListening
        case .understanding: return Copy.captureUnderstanding
        default: return Copy.captureTypePlaceholder
        }
    }

    /// Read-only chips plus quiet fixes. Ignore it and it fades away.
    private func savedRow(_ data: ParsedTaskData) -> some View {
        HStack(spacing: 5) {
            summaryChips(data)
            Spacer(minLength: 6)
            smallAction(Copy.captureSayAgain, icon: "mic") { redo(listening: true) }
            smallAction(Copy.captureEdit, icon: "pencil") { redo(listening: false) }
            smallAction(Copy.captureUndo, icon: "arrow.uturn.backward") { undo() }
        }
        .padding(.leading, 32)
    }

    @ViewBuilder
    private func summaryChips(_ data: ParsedTaskData) -> some View {
        let folder = data.inferredFolder ?? Folder.inboxName
        ChipView(text: folder, icon: DesignTokens.Colors.folderIcon(folder), color: DesignTokens.Colors.folder(folder), compact: true)
        if let when = Format.when(day: data.scheduledDate, time: data.scheduledTime) {
            ChipView(text: when, icon: "clock", color: DesignTokens.Colors.accent, compact: true)
        }
        if data.durationWasStated {
            ChipView(text: Format.minutes(data.duration), icon: "hourglass", color: DesignTokens.Colors.warm, compact: true)
        }
        ForEach(data.people.prefix(2), id: \.self) { person in
            ChipView(text: person, icon: "person.fill", color: DesignTokens.Colors.friends, compact: true)
        }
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

    /// Only chips that say something: folder, a time if there is one, a length
    /// only if you said one, people. Each opens a small menu to change it.
    private func editableChips(_ data: ParsedTaskData) -> some View {
        HStack(spacing: 5) {
            folderChip(data)
            if data.scheduledDate != nil || data.scheduledTime != nil { whenChip(data) } else { whenAddChip }
            if data.durationWasStated { durationChip(data) }
            ForEach(data.people, id: \.self) { person in
                ChipView(text: person, icon: "person.fill", color: DesignTokens.Colors.friends, onRemove: {
                    edit { data in data.people.removeAll { name in name == person } }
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
                Button(folder.name) { edit { data in data.inferredFolder = folder.name == Folder.inboxName ? nil : folder.name } }
            }
        } label: {
            ChipView(text: name, icon: DesignTokens.Colors.folderIcon(name), color: DesignTokens.Colors.folder(name), compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func whenChip(_ data: ParsedTaskData) -> some View {
        Menu { whenMenuItems } label: {
            ChipView(text: Format.when(day: data.scheduledDate, time: data.scheduledTime) ?? Copy.captureNoTime,
                     icon: "clock", color: DesignTokens.Colors.accent, compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var whenAddChip: some View {
        Menu { whenMenuItems } label: {
            ChipView(text: Copy.captureNoTime, icon: "clock", color: DesignTokens.Colors.textTertiary, compact: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder
    private var whenMenuItems: some View {
        Button(Copy.pickTodayEvening) { setWhen(dayOffset: 0, hour: 18) }
        Button(Copy.pickTomorrowMorning) { setWhen(dayOffset: 1, hour: 9) }
        Button(Copy.pickTomorrow) { setWhen(dayOffset: 1, hour: nil) }
        Button(Copy.pickThisWeekend) { setWeekend() }
        Divider()
        Button(Copy.pickNoTime) { edit { data in data.scheduledDate = nil; data.scheduledTime = nil } }
    }

    private func durationChip(_ data: ParsedTaskData) -> some View {
        Menu {
            ForEach([10, 15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                Button(Format.minutes(TimeInterval(minutes * 60))) {
                    edit { data in
                        data.duration = TimeInterval(minutes * 60)
                        data.durationWasStated = true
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
        inputText = ""
        lastSpoken = ""
        parsed = nil
        userEdited = false
        mode = .starting
        listenTask = Task { @MainActor in
            let access = await speech.ensureAccess()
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
                startTyping(note: Copy.captureVoiceOff)
            case .noOnDevice:
                startTyping(note: Copy.captureVoiceNoOnDevice)
            }
        }
    }

    /// Polls gently (5×/s). Stops after a pause once words were heard, or
    /// gives up calmly if nothing was heard at all.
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
        // The recognizer delivers its last words just after the audio ends.
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled, mode == .listening else { return }
        let text = trimmed(inputText)
        guard !text.isEmpty else {
            startTyping(note: Copy.captureDidntCatch)
            return
        }
        mode = .understanding
        let quick = parser.quickParse(text)
        parsed = quick
        let result = await parser.refine(text, base: quick, timeout: handsFreeModelCap)
        // Esc / hotkey during "understanding" cancels: nothing is saved.
        guard !Task.isCancelled, mode == .understanding else { return }
        save(result, text: text, edited: false)
    }

    private func stopListeningForTyping() {
        guard mode == .listening || mode == .starting else { return }
        listenTask?.cancel()
        speech.cancel()
        startTyping(note: nil)
    }

    private func startTyping(note: String?) {
        self.note = note
        mode = .typing
        inputFocused = true
        scheduleParse(inputText)
    }

    // MARK: - Typing

    private func submit() {
        switch mode {
        case .listening:
            listenTask?.cancel()
            listenTask = Task { @MainActor in await finishListening() }
        case .typing:
            let text = trimmed(inputText)
            guard !text.isEmpty else { return }
            refineTask?.cancel()
            save(parsed ?? parser.quickParse(text), text: text, edited: userEdited)
        default:
            break
        }
    }

    private func scheduleParse(_ text: String) {
        refineTask?.cancel()
        guard !trimmed(text).isEmpty else {
            parsed = nil
            userEdited = false
            return
        }
        let quick = parser.quickParse(text)
        if !userEdited { parsed = quick } else if var current = parsed {
            current.title = quick.title
            parsed = current
        }
        guard parser.status.isAvailable, !userEdited else { return }
        refineTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled else { return }
            let refined = await parser.refine(text, base: quick)
            guard !Task.isCancelled, !userEdited, text == inputText, mode == .typing else { return }
            parsed = refined
        }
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
        edit { data in
            data.scheduledDate = day
            data.scheduledTime = time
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

    private func save(_ data: ParsedTaskData, text: String, edited: Bool) {
        if speech.isRecording { speech.cancel() }
        if let old = replacingTaskID {
            deleteTask(id: old)
            replacingTaskID = nil
        }

        let task = TaskItem(
            title: data.title.isEmpty ? text : data.title,
            rawInput: text,
            scheduledDate: data.scheduledDate,
            scheduledTime: data.scheduledTime,
            duration: data.duration,
            inferredFolder: data.inferredFolder
        )
        task.durationWasStated = data.durationWasStated
        task.parsedBy = data.source.rawValue
        task.userEditedFields = edited
        modelContext.insert(task)
        attachPeople(data.people, to: task, from: text)
        try? modelContext.save()
        NotificationService.shared.scheduleReminders(for: task)

        // AI never blocks saving: if the model wasn't done, finish in the background.
        if !edited, data.source != .onDevice, parser.status.isAvailable {
            refineSavedTask(task, text: text, base: data)
        }

        saved = data
        savedTaskID = task.id
        savedText = text
        note = nil
        mode = .saved
        scheduleAutoClose(after: confirmationSeconds)
    }

    private func scheduleAutoClose(after seconds: Double) {
        closeTask?.cancel()
        closeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, mode == .saved, !hovering else { return }
            onDismiss()
        }
    }

    /// "Say again" / "Edit": the next save replaces the one just made.
    private func redo(listening: Bool) {
        closeTask?.cancel()
        replacingTaskID = savedTaskID
        saved = nil
        if listening {
            beginListening()
        } else {
            inputText = savedText
            userEdited = false
            startTyping(note: nil)
        }
    }

    private func undo() {
        closeTask?.cancel()
        if let id = savedTaskID { deleteTask(id: id) }
        savedTaskID = nil
        onDismiss()
    }

    private func deleteTask(id: UUID) {
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        guard let task = try? modelContext.fetch(descriptor).first else { return }
        NotificationService.shared.cancelReminders(for: task)
        modelContext.delete(task)
        try? modelContext.save()
    }

    private func cancelAndClose() {
        listenTask?.cancel()
        refineTask?.cancel()
        speech.cancel()
        onDismiss()
    }

    private func tearDown() {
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
    /// Never touches the duration (the model doesn't get to invent one) and
    /// only adds people that are written in the input.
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
            for name in refined.people where !known.contains(name.lowercased()) {
                let person = Person(name: name, extractedFrom: text)
                context.insert(person)
                saved.people.append(person)
            }
            try? context.save()
            NotificationService.shared.scheduleReminders(for: saved)
        }
    }

    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct CaptureSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}
