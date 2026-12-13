import SwiftUI
import SwiftData
import ServiceManagement
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var parser = ParserService()
    @ObservedObject private var notifications = NotificationService.shared
    @ObservedObject private var tracker = UsageTracker.shared

    @AppStorage(ParserService.onDeviceEnabledKey) private var onDeviceEnabled = true
    @AppStorage(CompanionService.enabledKey) private var showPet = true
    @AppStorage(AppDelegate.listenOnHotkeyKey) private var listenOnHotkey = true
    @AppStorage(SpeechService.languageKey) private var captureLanguage = ""
    @State private var voiceLanguages: [Locale] = []
    @State private var languagesLoaded = false
    @State private var corrections: [SpellingCorrection] = SpellingCorrections.load()
    @State private var newHeard = ""
    @State private var newWritten = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var showingDeleteAlert = false
    @State private var exportURL: URL?
    @State private var message: String?

    var body: some View {
        Form {
            Section(Copy.settingsGeneral) {
                Toggle(Copy.settingsLaunchAtLogin, isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in setLaunchAtLogin(newValue) }
                CaptureShortcutSettingsRow()
                Toggle(Copy.captureListenSetting, isOn: $listenOnHotkey)
                Text(Copy.captureListenSettingHelp)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Toggle(Copy.settingsPet, isOn: $showPet)
            }

            Section(Copy.settingsNotifications) {
                if notifications.isAuthorized {
                    Label(Copy.settingsRemindersOn, systemImage: "bell.badge")
                } else if notifications.authorizationStatus == .notDetermined {
                    Button(Copy.settingsEnableReminders) {
                        Task { await notifications.requestAuthorization() }
                    }
                } else {
                    Text(Copy.settingsRemindersOff)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Text(Copy.settingsRemindersHint)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            
            GentleRemindersSettingsSection()

            FirstThingSettingsSection()
            CueNudgeSettingsSection()

            Section(Copy.settingsVoice) {
                Picker(Copy.settingsVoiceLanguage, selection: $captureLanguage) {
                    Text(String(format: Copy.settingsVoiceSameAsMac, SpeechService.displayName(Locale.current))).tag("")
                    ForEach(voiceLanguages, id: \.identifier) { locale in
                        Text(SpeechService.displayName(locale)).tag(locale.identifier)
                    }
                }
                Text(languagesLoaded && voiceLanguages.isEmpty ? Copy.settingsVoiceNoneOnDevice : Copy.settingsVoiceLanguageHelp)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }

            Section(Copy.settingsSpelling) {
                Text(Copy.settingsSpellingHelp)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                ForEach(corrections) { item in
                    HStack {
                        Text(item.heard)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .strikethrough(true, color: DesignTokens.Colors.textTertiary)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.Colors.textTertiary)
                            .accessibilityHidden(true)
                        Text(item.written)
                        Spacer()
                        Button {
                            corrections.removeAll { $0.id == item.id }
                            SpellingCorrections.save(corrections)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .help(Copy.settingsSpellingRemove)
                        .accessibilityLabel(Copy.settingsSpellingRemove)
                    }
                }
                HStack {
                    TextField(Copy.settingsSpellingHeard, text: $newHeard)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .accessibilityHidden(true)
                    TextField(Copy.settingsSpellingWritten, text: $newWritten)
                        .onSubmit(addCorrection)
                    Button(Copy.settingsSpellingAdd, action: addCorrection)
                        .disabled(newHeard.trimmingCharacters(in: .whitespaces).isEmpty || newWritten.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            FoldersSettingsSection()

            MacCalendarSettingsSection()

            ComposioSettingsSection()

            BackupSettingsSection()

            Section(Copy.settingsParser) {
                Toggle(Copy.settingsParserOnDevice, isOn: $onDeviceEnabled)
                    .onChange(of: onDeviceEnabled) { _, _ in parser.refreshStatus() }
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: parser.status.isAvailable ? "sparkles" : "bolt")
                        .foregroundStyle(parser.status.isAvailable ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(parser.status.message)
                        Text(String(format: Copy.settingsParserChain, parser.availableParsers.joined(separator: " → ")))
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                }
                Text(Copy.settingsParserNoKey)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Button(Copy.settingsCheckAgain) { parser.refreshStatus() }
            }

            Section(Copy.settingsUsageTracking) {
                Toggle(Copy.settingsUsageToggle, isOn: $tracker.isEnabled)
                Text(Copy.insightsStores)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            
            Section(Copy.settingsMethods) {
                Text(Copy.settingsMethodsNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section(Copy.settingsData) {
                Button(Copy.settingsExportData, action: exportData)
                if let exportURL {
                    HStack {
                        Text(exportURL.lastPathComponent)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .textSelection(.enabled)
                        Spacer()
                        Button(Copy.settingsShowInFinder) {
                            NSWorkspace.shared.activateFileViewerSelecting([exportURL])
                        }
                    }
                }
                Button(Copy.settingsDeleteAll, role: .destructive) { showingDeleteAlert = true }
                if let message {
                    Text(message)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }

            Section(Copy.settingsAbout) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Copy.aboutName).font(DesignTokens.Typography.bodyBold)
                    Text(Copy.aboutLine1)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Text(Copy.aboutLine2)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 640)
        .onAppear {
            parser.refreshStatus()
            notifications.refresh()
            corrections = SpellingCorrections.load()
            // Checking each language takes a moment; keep Settings responsive.
            Task.detached(priority: .utility) {
                let found = SpeechService.onDeviceLanguages()
                await MainActor.run {
                    voiceLanguages = found
                    languagesLoaded = true
                }
            }
        }
        .alert(Copy.settingsDeleteConfirm, isPresented: $showingDeleteAlert) {
            Button(Copy.cancel, role: .cancel) {}
            Button(Copy.settingsDeleteAll, role: .destructive, action: deleteAllData)
        } message: {
            Text(Copy.settingsDeleteMessage)
        }
    }

    private func addCorrection() {
        let heard = newHeard.trimmingCharacters(in: .whitespacesAndNewlines)
        let written = newWritten.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heard.isEmpty, !written.isEmpty else { return }
        SpellingCorrections.add(heard: heard, written: written)
        corrections = SpellingCorrections.load()
        newHeard = ""
        newWritten = ""
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            message = Copy.settingsLoginItemProblem
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func exportData() {
        do {
            exportURL = try PersistenceController.shared.exportAllData(from: modelContext.container)
            message = nil
        } catch {
            message = Copy.errorGeneric
        }
    }

    private func deleteAllData() {
        do {
            // Every focus session is about to go, through another context:
            // let go of the running one first so the menu bar never reads a
            // deleted session.
            FocusSessions.releaseActive()
            try PersistenceController.shared.deleteAllData(from: modelContext.container)
            UNUserNotificationCenterHelper.removeAll()
            exportURL = nil
            message = Copy.settingsDeleted
        } catch {
            message = Copy.errorGeneric
        }
    }
}

enum UNUserNotificationCenterHelper {
    static func removeAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}


/// Optional, read-only Mac Calendar (EventKit). Off by default.
struct MacCalendarSettingsSection: View {
    @AppStorage(MacCalendarService.enabledKey) private var macCalendarOn = false
    @AppStorage(GetReadyLogic.enabledKey) private var getReadyOn = false
    @AppStorage(GetReadyLogic.minutesKey) private var getReadyMinutes = GetReadyLogic.defaultMinutes
    @ObservedObject private var macCalendar = MacCalendarService.shared

    var body: some View {
        Section(Copy.settingsMacCalendar) {
            Toggle(Copy.settingsMacCalendarToggle, isOn: $macCalendarOn)
                .onChange(of: macCalendarOn) { _, on in
                    guard on else { return }
                    Task { @MainActor in _ = await macCalendar.requestAccess() }
                }
            Text(Copy.settingsMacCalendarNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            if macCalendarOn {
                if macCalendar.hasAccess {
                    Text(Copy.settingsMacCalendarReady)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.success)
                } else if macCalendar.status == .denied || macCalendar.status == .restricted {
                    HStack {
                        Text(Copy.settingsMacCalendarDenied)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                        Button(Copy.settingsOpenPrivacy) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
                // Get ready line: reads the events above, never asks for access itself.
                Toggle(Copy.getReadySettingToggle, isOn: $getReadyOn)
                Text(Copy.getReadySettingNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                if getReadyOn {
                    Picker(Copy.getReadyMinutesLabel, selection: $getReadyMinutes) {
                        ForEach(GetReadyLogic.minuteChoices, id: \.self) { m in
                            Text(String(format: Copy.getReadyMinutesChoice, m)).tag(m)
                        }
                    }
                }
            }
        }
        .onAppear { macCalendar.refresh() }
    }
}


/// Optional Google Calendar through Composio, and the AI "add to calendar"
/// helper. Both off by default; Yapi works fully with both off.
struct ComposioSettingsSection: View {
    @AppStorage(ComposioCalendarService.enabledKey) private var enabled = false
    @AppStorage(ComposioCalendarService.assistantKey) private var assistant = false
    @AppStorage(ComposioCalendarService.showEventsKey) private var showEvents = false
    @ObservedObject private var composio = ComposioCalendarService.shared
    @State private var keyField = ""

    var body: some View {
        Section(Copy.composioSection) {
            Toggle(Copy.composioToggle, isOn: $enabled)
                .onChange(of: enabled) { _, _ in composio.settingsChanged() }
            Text(Copy.composioPrivacy)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if enabled {
                if composio.hasKey {
                    HStack {
                        Label(Copy.composioKeySaved, systemImage: "key.fill")
                            .font(DesignTokens.Typography.callout)
                        Spacer()
                        Button(Copy.composioRemoveKey) { composio.removeKey() }
                    }
                } else {
                    HStack {
                        SecureField(Copy.composioKeyPlaceholder, text: $keyField)
                            .textFieldStyle(.roundedBorder)
                        Button(Copy.composioSaveKey) {
                            composio.saveKey(keyField)
                            keyField = ""
                        }
                        .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text(Copy.composioKeyNote)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }

                HStack(spacing: 8) {
                    statusLabel
                    Spacer()
                    switch composio.state {
                    case .connected:
                        Button(Copy.composioDisconnect) { Task { await composio.disconnect() } }
                    case .connecting:
                        Button(Copy.composioCancel) { composio.cancelConnect() }
                    case .notConnected, .problem:
                        Button(Copy.composioConnect) { composio.connect() }
                            .disabled(!composio.hasKey)
                    default:
                        EmptyView()
                    }
                }

                Toggle(Copy.calendarAssistantToggle, isOn: $assistant)
                Text(Copy.calendarAssistantNote)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle(Copy.composioShowEvents, isOn: $showEvents)
                    .disabled(!composio.isConnected)
            }
        }
        .onAppear { if enabled { Task { await composio.refresh() } } }
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch composio.state {
        case .off:
            EmptyView()
        case .needsKey:
            Text(Copy.composioStatusNeedsKey).font(DesignTokens.Typography.caption).foregroundStyle(DesignTokens.Colors.textSecondary)
        case .notConnected:
            Text(Copy.composioStatusNotConnected).font(DesignTokens.Typography.caption).foregroundStyle(DesignTokens.Colors.textSecondary)
        case .connecting:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(Copy.composioStatusConnecting).font(DesignTokens.Typography.caption).foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        case .connected:
            Label(Copy.composioStatusConnected, systemImage: "checkmark.circle.fill")
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.success)
        case .problem(let message):
            Text(message).font(DesignTokens.Typography.caption).foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }
}

/// Optional limits for reminders: a few a day, quiet hours. Off by default.
struct GentleRemindersSettingsSection: View {
    @ObservedObject private var service = GentleReminderService.shared

    var body: some View {
        Section(Copy.gentleRemindersTitle) {
            Toggle(Copy.gentleRemindersToggle, isOn: $service.isEnabled)
                .onChange(of: service.isEnabled) { _, _ in service.saveSettings() }
            if service.isEnabled {
                Stepper(String(format: Copy.gentleRemindersMaxPerDay, service.maxPerDay), value: $service.maxPerDay, in: 1...10)
                    .onChange(of: service.maxPerDay) { _, _ in service.saveSettings() }
                HStack {
                    Text(Copy.gentleRemindersQuietLabel)
                    Spacer()
                    Picker("", selection: $service.quietStartHour) {
                        ForEach(0..<24, id: \.self) { h in Text(Self.hourText(h)).tag(h) }
                    }
                    .labelsHidden()
                    .frame(width: 96)
                    Text(Copy.gentleRemindersTo)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                    Picker("", selection: $service.quietEndHour) {
                        ForEach(0..<24, id: \.self) { h in Text(Self.hourText(h)).tag(h) }
                    }
                    .labelsHidden()
                    .frame(width: 96)
                }
                .onChange(of: service.quietStartHour) { _, _ in service.saveSettings() }
                .onChange(of: service.quietEndHour) { _, _ in service.saveSettings() }
            }
            Text(Copy.gentleRemindersNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func hourText(_ hour: Int) -> String {
        let d = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return Format.time(d)
    }
}

/// Tomorrow's first thing, picked in the evening from the menu bar. Off by
/// default. No notification: the row only shows when he opens the menu bar.
struct FirstThingSettingsSection: View {
    @AppStorage(FirstThingLogic.enabledKey) private var enabled = false
    @AppStorage(FirstThingLogic.eveningHourKey) private var eveningHour = FirstThingLogic.defaultEveningHour

    var body: some View {
        Section(Copy.firstThingSettingsSection) {
            Toggle(Copy.firstThingSettingsToggle, isOn: $enabled)
            if enabled {
                Picker(Copy.firstThingSettingsFrom, selection: $eveningHour) {
                    ForEach(FirstThingLogic.eveningHours, id: \.self) { h in
                        Text(GentleRemindersSettingsSection.hourText(h)).tag(h)
                    }
                }
            }
            Text(Copy.firstThingSettingsNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Move Yapi to a new Mac: export one readable file, import it there.
struct BackupSettingsSection: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(BackupService.autoExportKey) private var autoExport = false
    @State private var message: String?
    @State private var preview: BackupService.Preview?
    @State private var folderName: String? = BackupService.autoExportFolderName
    @State private var lastExport: Date? = BackupService.lastAutoExport

    var body: some View {
        Section(Copy.backupSection) {
            Text(Copy.backupNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(Copy.backupExport, action: exportNow)
                Button(Copy.backupImport, action: chooseImport)
                Spacer()
            }
            if let message {
                Text(message)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Toggle(Copy.backupAutoToggle, isOn: $autoExport)
                .onChange(of: autoExport) { _, on in
                    if on, folderName == nil { chooseFolder() }
                    if on { BackupService.autoExportIfDue(context: modelContext); lastExport = BackupService.lastAutoExport }
                }
            if autoExport {
                HStack {
                    Text(folderName.map { String(format: Copy.backupAutoFolder, $0) } ?? Copy.backupAutoNoFolder)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    Spacer()
                    Button(Copy.backupChooseFolder, action: chooseFolder)
                }
                if let lastExport {
                    Text(String(format: Copy.backupAutoLast, Format.day(lastExport), Format.time(lastExport)))
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                }
            }
        }
        .sheet(item: Binding(get: { preview.map(PreviewBox.init) }, set: { preview = $0?.preview })) { box in
            BackupImportSheet(preview: box.preview) { mode in
                apply(box.preview, mode: mode)
            } onCancel: {
                preview = nil
            }
        }
    }

    private struct PreviewBox: Identifiable {
        let preview: BackupService.Preview
        var id: URL { preview.url }
    }

    private func exportNow() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = YapiBackup.fileName()
        panel.allowedContentTypes = [BackupService.contentType]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let backup = try BackupService.makeBackup(context: modelContext)
            try BackupService.write(backup, to: url)
            let c = backup.counts
            message = String(format: Copy.backupExported, c.tasks, c.habits, c.journal)
        } catch {
            message = Copy.backupFailed
        }
    }

    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [BackupService.contentType, .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            preview = try BackupService.preview(url: url, context: modelContext)
            message = nil
        } catch YapiBackup.ReadError.newerVersion {
            message = Copy.backupNewer
        } catch {
            message = Copy.backupUnreadable
        }
    }

    private func apply(_ preview: BackupService.Preview, mode: BackupService.Mode) {
        do {
            let safety = try BackupService.apply(preview.backup, mode: mode, context: modelContext)
            message = mode == .replace
                ? String(format: Copy.backupReplaced, safety?.lastPathComponent ?? "")
                : String(format: Copy.backupMerged, preview.plan.newTasks, preview.plan.newHabits)
        } catch {
            message = Copy.backupFailed
        }
        self.preview = nil
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = Copy.backupChooseFolder
        guard panel.runModal() == .OK, let url = panel.url else {
            if folderName == nil { autoExport = false }
            return
        }
        do {
            try BackupService.rememberFolder(url)
            folderName = url.lastPathComponent
        } catch {
            message = Copy.backupFailed
            autoExport = false
        }
    }
}

/// Counts first, then merge or replace.
struct BackupImportSheet: View {
    let preview: BackupService.Preview
    var onChoose: (BackupService.Mode) -> Void
    var onCancel: () -> Void

    var body: some View {
        let c = preview.backup.counts
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.backupImportTitle).font(DesignTokens.Typography.title3)
            Text(String(format: Copy.backupImportFrom, Format.day(preview.backup.exportedAt), Format.time(preview.backup.exportedAt)))
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                row(Copy.backupCountTasks, c.tasks)
                row(Copy.backupCountHabits, c.habits)
                row(Copy.backupCountCheckIns, c.checkIns)
                row(Copy.backupCountJournal, c.journal)
                row(Copy.backupCountFolders, c.folders)
                row(Copy.backupCountSettings, c.settings)
            }
            Text(String(format: Copy.backupMergeExplain, preview.plan.newTasks, preview.plan.newHabits, preview.plan.skipped))
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(Copy.backupReplaceExplain)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(Copy.backupCancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(Copy.backupReplace) { onChoose(.replace) }
                Button(Copy.backupMerge) { onChoose(.merge) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 420)
    }

    private func row(_ label: String, _ n: Int) -> some View {
        GridRow {
            Text(label).font(DesignTokens.Typography.callout)
            Text("\(n)").font(DesignTokens.Typography.callout).monospacedDigit()
        }
    }
}

/// When / I'll plans that fire on their cue: "When I open Xcode" nudges
/// once when Xcode comes to the front. Off by default.
struct CueNudgeSettingsSection: View {
    @AppStorage(CueWatcher.enabledKey) private var nudgeOnAppOpen = false

    var body: some View {
        Section(Copy.cueNudgeTitle) {
            Toggle(Copy.cueNudgeToggle, isOn: $nudgeOnAppOpen)
                .onChange(of: nudgeOnAppOpen) { _, _ in CueWatcher.shared.syncWithSetting() }
            Text(Copy.cueNudgeNote)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
