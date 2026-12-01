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
        }
        .alert(Copy.settingsDeleteConfirm, isPresented: $showingDeleteAlert) {
            Button(Copy.cancel, role: .cancel) {}
            Button(Copy.settingsDeleteAll, role: .destructive, action: deleteAllData)
        } message: {
            Text(Copy.settingsDeleteMessage)
        }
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
