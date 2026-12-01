import SwiftUI
import SwiftData

/// Global-hotkey capture. Type or speak, press Return. Nothing is required.
///
/// - Chips appear instantly from the rule parser while you type.
/// - The on-device model refines them in the background (never blocks Save).
/// - Any chip can be changed or removed in one click; Yapi never overrides that.
struct CaptureView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    @StateObject private var speech = SpeechService()
    @StateObject private var parser = ParserService()

    @State private var inputText = ""
    @State private var parsed: ParsedTaskData?
    @State private var userEdited = false
    @State private var refineTask: Task<Void, Never>?
    @State private var savedFlash = false
    @FocusState private var inputFocused: Bool

    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            header
            inputRow
            chips
            footer
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(width: 560)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.xl, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
        )
        .overlay(alignment: .center) {
            if savedFlash {
                Label(Copy.captureSaved, systemImage: "checkmark.circle.fill")
                    .font(DesignTokens.Typography.bodyBold)
                    .foregroundStyle(DesignTokens.Colors.success)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.thickMaterial, in: Capsule())
                    .transition(.opacity)
            }
        }
        .onAppear {
            inputFocused = true
            parser.prewarm()
        }
        .onDisappear {
            refineTask?.cancel()
            speech.cancel()
        }
        .onExitCommand { onDismiss() }
        .onChange(of: inputText) { _, newValue in
            scheduleParse(newValue)
        }
        .onChange(of: speech.transcribedText) { _, newText in
            if !newText.isEmpty { inputText = newText }
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            Text(Copy.captureTitle)
                .font(DesignTokens.Typography.title3)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
            Spacer()
            Text(Copy.captureHotkeyHint)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
        }
    }

    private var inputRow: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            TextField(Copy.capturePlaceholder, text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(DesignTokens.Typography.captureInput)
                .lineLimit(1...4)
                .focused($inputFocused)
                .onSubmit(save)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous))

            Button(action: toggleSpeech) {
                ZStack {
                    Circle()
                        .fill(speech.isRecording ? DesignTokens.Colors.recording.opacity(0.18) : Color.primary.opacity(0.05))
                        .frame(width: 46, height: 46)
                        .scaleEffect(speech.isRecording ? 1 + CGFloat(speech.level) * 0.25 : 1)
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(speech.isRecording ? DesignTokens.Colors.recording : DesignTokens.Colors.accent)
                }
            }
            .buttonStyle(.plain)
            .help(speech.isRecording ? Copy.captureSpeechRecording : Copy.captureSpeechButton)
            .accessibilityLabel(speech.isRecording ? Copy.captureSpeechRecording : Copy.captureSpeechButton)
        }
    }

    @ViewBuilder
    private var chips: some View {
        if let parsed, !inputText.trimmingCharacters(in: .whitespaces).isEmpty {
            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                folderChip(parsed)
                whenChip(parsed)
                durationChip(parsed)
                ForEach(parsed.people, id: \.self) { person in
                    ChipView(text: person, icon: "person.fill", color: DesignTokens.Colors.friends) {
                        edit { data in data.people.removeAll { $0 == person } }
                    }
                }
            }
            .transition(.opacity)
        }
    }

    private func folderChip(_ parsed: ParsedTaskData) -> some View {
        let name = parsed.inferredFolder ?? Folder.inboxName
        return Menu {
            ForEach(folders) { folder in
                Button(folder.name) { edit { $0.inferredFolder = folder.name == Folder.inboxName ? nil : folder.name } }
            }
        } label: {
            ChipView(text: name, icon: DesignTokens.Colors.folderIcon(name), color: DesignTokens.Colors.folder(name))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func whenChip(_ parsed: ParsedTaskData) -> some View {
        let label = Format.when(day: parsed.scheduledDate, time: parsed.scheduledTime) ?? Copy.captureNoTime
        return Menu {
            Button(Copy.pickTodayEvening) { setWhen(dayOffset: 0, hour: 18) }
            Button(Copy.pickTomorrowMorning) { setWhen(dayOffset: 1, hour: 9) }
            Button(Copy.pickTomorrow) { setWhen(dayOffset: 1, hour: nil) }
            Button(Copy.pickThisWeekend) { setWeekend() }
            Divider()
            Button(Copy.pickNoTime) { edit { $0.scheduledDate = nil; $0.scheduledTime = nil } }
        } label: {
            ChipView(
                text: label,
                icon: "clock",
                color: parsed.scheduledDate == nil ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.accent
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func durationChip(_ parsed: ParsedTaskData) -> some View {
        Menu {
            ForEach([10, 15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                Button(Format.minutes(TimeInterval(minutes * 60))) {
                    edit {
                        $0.duration = TimeInterval(minutes * 60)
                        $0.durationWasStated = true
                    }
                }
            }
        } label: {
            ChipView(text: "~" + Format.minutes(parsed.duration), icon: "hourglass", color: DesignTokens.Colors.warm)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var footer: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: parser.lastSource == .onDevice ? "sparkles" : "bolt")
                .font(.system(size: 11))
            Text(statusLine)
                .font(DesignTokens.Typography.caption)
            if parser.isRefining {
                ProgressView().controlSize(.mini)
            }
            Spacer()
            Button(Copy.captureButton, action: save)
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 120)
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .foregroundStyle(DesignTokens.Colors.textTertiary)
    }

    private var statusLine: String {
        if userEdited { return Copy.captureStatusEdited }
        if parser.lastSource == .onDevice { return Copy.captureStatusOnDevice }
        return parser.status.isAvailable ? Copy.captureStatusRulesFirst : Copy.captureStatusRules
    }

    // MARK: - Parsing

    private func scheduleParse(_ text: String) {
        refineTask?.cancel()
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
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

        // Debounced on-device refinement while typing pauses.
        refineTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled else { return }
            let refined = await parser.refine(text, base: quick)
            guard !Task.isCancelled, !userEdited, text == inputText else { return }
            withAnimation(DesignTokens.Animation.gentle) { parsed = refined }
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

    // MARK: - Actions

    private func toggleSpeech() {
        if speech.isRecording {
            speech.stopRecording()
            return
        }
        Task { @MainActor in
            if !speech.isAvailable { await speech.requestAccess() }
            do {
                try speech.startRecording()
            } catch {
                inputFocused = true
            }
        }
    }

    private func save() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if speech.isRecording { speech.stopRecording() }
        refineTask?.cancel()

        let data = parsed ?? parser.quickParse(text)
        let task = TaskItem(
            title: data.title.isEmpty ? text : data.title,
            rawInput: text,
            scheduledDate: data.scheduledDate,
            scheduledTime: data.scheduledTime,
            duration: data.duration,
            inferredFolder: data.inferredFolder
        )
        task.parsedBy = data.source.rawValue
        task.userEditedFields = userEdited
        modelContext.insert(task)
        attachPeople(data.people, to: task, from: text)
        try? modelContext.save()
        NotificationService.shared.scheduleReminders(for: task)

        // AI never blocks saving: if the model wasn't done, finish in the background.
        if !userEdited, data.source != .onDevice, parser.status.isAvailable {
            refineSavedTask(task, text: text, base: data)
        }

        withAnimation(DesignTokens.Animation.gentle) { savedFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onDismiss() }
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

    /// Runs after the panel is gone; uses the shared container directly.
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
            saved.duration = refined.duration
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
}
