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
                LabeledContent(Copy.settingsHotkey, value: Copy.hotkeyDisplay)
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
                    }
                }
                HStack {
                    TextField(Copy.settingsSpellingHeard, text: $newHeard)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                    TextField(Copy.settingsSpellingWritten, text: $newWritten)
                        .onSubmit(addCorrection)
                    Button(Copy.settingsSpellingAdd, action: addCorrection)
                        .disabled(newHeard.trimmingCharacters(in: .whitespaces).isEmpty || newWritten.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            MacCalendarSettingsSection()

            Section(Copy.settingsParser) {
                Toggle(Copy.settingsParserOnDevice, isOn: $onDeviceEnabled)
                    .onChange(of: onDeviceEnabled) { _, _ in parser.refreshStatus() }
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: parser.status.isAvailable ? "sparkles" : "bolt")
                        .foregroundStyle(parser.status.isAvailable ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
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
            }
        }
        .onAppear { macCalendar.refresh() }
    }
}
