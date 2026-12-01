import SwiftUI
import SwiftData
import ServiceManagement

// Settings view
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var parserService: ParserService
    @StateObject private var notificationService = NotificationService()
    
    @AppStorage("launchAtLogin") private var launchAtLogin = false
    @State private var showingExportSheet = false
    @State private var showingDeleteAlert = false
    @State private var exportURL: URL?
    
    init() {
        _parserService = StateObject(wrappedValue: ParserService(folders: Folder.defaultFolders))
    }
    
    var body: some View {
        Form {
            // General
            Section("General") {
                Toggle(Copy.settingsLaunchAtLogin, isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }
            }
            
            // Notifications
            Section("Notifications") {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Toggle(Copy.settingsNotifications, isOn: .constant(notificationService.authorizationStatus == .authorized))
                        .disabled(true)
                    
                    if notificationService.authorizationStatus == .notDetermined {
                        Button("Enable Notifications") {
                            Task {
                                try? await notificationService.requestAuthorization()
                            }
                        }
                    }
                    
                    Text("Two-step gentle reminders (heads-up, then go-now)")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
            }
            
            // Task Parsing
            Section("Task Parsing") {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    Text("Current parser: \(parserService.currentParser)")
                        .font(DesignTokens.Typography.body)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    Text("Available: \(parserService.availableParsers.joined(separator: ", "))")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                    
                    Text("Priority: On-device AI (when available) → Rule-based (always available)")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textTertiary)
                    
                    // Remote API toggle (optional, off by default)
                    Toggle("Enable remote API parsing (optional)", isOn: $parserService.useRemoteAPI)
                    
                    if parserService.useRemoteAPI {
                        Text("⚠️ Remote API requires configuration and costs money. Keep off unless needed.")
                            .font(DesignTokens.Typography.caption)
                            .foregroundColor(DesignTokens.Colors.warning)
                    }
                }
            }
            
            // Data Management
            Section("Data") {
                Button(Copy.settingsExportData) {
                    exportData()
                }
                
                Button(Copy.settingsDeleteAll, role: .destructive) {
                    showingDeleteAlert = true
                }
            }
            
            // About
            Section("About") {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Text("Yapi - Yet another pal inside")
                        .font(DesignTokens.Typography.bodyBold)
                    
                    Text("An ADHD/neurodivergent-friendly task manager")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                    
                    Text("Local-first, privacy-focused, calm design")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textTertiary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 600)
        .alert(Copy.settingsDeleteConfirm, isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete All", role: .destructive) {
                deleteAllData()
            }
        }
        .sheet(isPresented: $showingExportSheet) {
            if let url = exportURL {
                ExportSheetView(url: url)
            }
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
            print("Launch at login error: \(error)")
        }
    }
    
    private func exportData() {
        guard let container = modelContext.container as? ModelContainer else { return }
        
        do {
            let url = try PersistenceController.shared.exportAllData(from: container)
            exportURL = url
            showingExportSheet = true
        } catch {
            print("Export error: \(error)")
        }
    }
    
    private func deleteAllData() {
        guard let container = modelContext.container as? ModelContainer else { return }
        
        do {
            try PersistenceController.shared.deleteAllData(from: container)
        } catch {
            print("Delete error: \(error)")
        }
    }
}

// Export sheet
struct ExportSheetView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("Data Exported")
                .font(DesignTokens.Typography.title2)
            
            Text("Your data has been exported to:")
                .font(DesignTokens.Typography.body)
            
            Text(url.path)
                .font(DesignTokens.Typography.caption)
                .foregroundColor(DesignTokens.Colors.textSecondary)
                .textSelection(.enabled)
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Colors.surface)
                .cornerRadius(DesignTokens.CornerRadius.md)
            
            Button("Show in Finder") {
                NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
                dismiss()
            }
            
            Button("Done") {
                dismiss()
            }
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(width: 400, height: 300)
    }
}
