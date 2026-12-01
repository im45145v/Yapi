import SwiftUI
import SwiftData
import AVFoundation

// Feature 9: Voice journal (light build)
// Record audio + timestamp + transcript if available
// Dumb dump, no metrics
struct JournalView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \JournalEntry.timestamp, order: .reverse) private var entries: [JournalEntry]
    
    @StateObject private var speechService = SpeechService()
    @State private var showingRecorder = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            Text(Copy.journalTitle)
                                .font(DesignTokens.Typography.title1)
                                .foregroundColor(DesignTokens.Colors.textPrimary)
                            
                            Text(Copy.journalDump)
                                .font(DesignTokens.Typography.caption)
                                .foregroundColor(DesignTokens.Colors.textSecondary)
                        }
                        
                        Spacer()
                        
                        Button(action: { showingRecorder = true }) {
                            HStack {
                                Image(systemName: "mic.fill")
                                Text(Copy.journalRecord)
                            }
                            .font(DesignTokens.Typography.bodyBold)
                            .padding(.horizontal, DesignTokens.Spacing.md)
                            .padding(.vertical, DesignTokens.Spacing.sm)
                            .background(DesignTokens.Colors.accent)
                            .foregroundColor(.white)
                            .cornerRadius(DesignTokens.CornerRadius.md)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, DesignTokens.Spacing.xl)
                    
                    // Entries
                    if entries.isEmpty {
                        VStack(spacing: DesignTokens.Spacing.md) {
                            Image(systemName: "waveform")
                                .font(.system(size: 48))
                                .foregroundColor(DesignTokens.Colors.textTertiary)
                            
                            Text(Copy.journalNoEntries)
                                .font(DesignTokens.Typography.body)
                                .foregroundColor(DesignTokens.Colors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DesignTokens.Spacing.xxl)
                    } else {
                        LazyVStack(spacing: DesignTokens.Spacing.md) {
                            ForEach(entries) { entry in
                                JournalEntryRow(entry: entry)
                            }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.xl)
                    }
                }
                .padding(.vertical, DesignTokens.Spacing.xl)
            }
            .sheet(isPresented: $showingRecorder) {
                JournalRecorderView()
            }
        }
    }
}

// Journal entry row
struct JournalEntryRow: View {
    let entry: JournalEntry
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(formatTimestamp(entry.timestamp))
                .font(DesignTokens.Typography.caption)
                .foregroundColor(DesignTokens.Colors.textSecondary)
            
            Text(entry.text)
                .font(DesignTokens.Typography.body)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            if let audioURL = entry.audioFileURL {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    Image(systemName: "waveform")
                        .font(.system(size: 12))
                    Text("\(Int(entry.duration))s audio")
                        .font(DesignTokens.Typography.caption)
                }
                .foregroundColor(DesignTokens.Colors.accent)
            }
        }
        .padding(DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.CornerRadius.md)
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// Journal recorder sheet
struct JournalRecorderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    
    @StateObject private var speechService = SpeechService()
    @State private var audioRecorder: AVAudioRecorder?
    @State private var recordingURL: URL?
    @State private var isRecording = false
    @State private var recordingDuration: TimeInterval = 0
    
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(spacing: DesignTokens.Spacing.xl) {
            Spacer()
            
            // Recording indicator
            if isRecording {
                VStack(spacing: DesignTokens.Spacing.md) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 20, height: 20)
                        .opacity(0.8)
                    
                    Text(Copy.journalRecording)
                        .font(DesignTokens.Typography.title2)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    Text(formatDuration(recordingDuration))
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    
                    // Live transcription if available
                    if !speechService.transcribedText.isEmpty {
                        Text(speechService.transcribedText)
                            .font(DesignTokens.Typography.body)
                            .foregroundColor(DesignTokens.Colors.textSecondary)
                            .padding(DesignTokens.Spacing.md)
                            .background(DesignTokens.Colors.surface)
                            .cornerRadius(DesignTokens.CornerRadius.md)
                            .padding(.horizontal, DesignTokens.Spacing.xl)
                    }
                }
            } else {
                Text("Ready to record")
                    .font(DesignTokens.Typography.title2)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
            }
            
            Spacer()
            
            // Record/Stop button
            Button(action: toggleRecording) {
                Text(isRecording ? Copy.journalStop : Copy.journalRecord)
                    .font(DesignTokens.Typography.bodyBold)
                    .frame(maxWidth: .infinity)
                    .padding(DesignTokens.Spacing.md)
                    .background(isRecording ? DesignTokens.Colors.warning : DesignTokens.Colors.accent)
                    .foregroundColor(.white)
                    .cornerRadius(DesignTokens.CornerRadius.md)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, DesignTokens.Spacing.xl)
        }
        .padding(.vertical, DesignTokens.Spacing.xl)
        .frame(width: 400, height: 400)
        .onReceive(timer) { _ in
            if isRecording {
                recordingDuration += 1
            }
        }
    }
    
    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        // Setup audio recording
        let fileName = "journal-\(Date().timeIntervalSince1970).m4a"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        recordingURL = url
        
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        
        do {
            audioRecorder = try AVAudioRecorder(url: url, settings: settings)
            audioRecorder?.record()
            isRecording = true
            recordingDuration = 0
            
            // Start speech recognition if available
            try? speechService.startRecording()
        } catch {
            print("Recording failed: \(error)")
        }
    }
    
    private func stopRecording() {
        audioRecorder?.stop()
        speechService.stopRecording()
        isRecording = false
        
        // Save entry
        let entry = JournalEntry(
            text: speechService.transcribedText.isEmpty ? "(Audio only)" : speechService.transcribedText,
            audioFileURL: recordingURL?.path,
            duration: recordingDuration
        )
        
        modelContext.insert(entry)
        try? modelContext.save()
        
        dismiss()
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let secs = Int(seconds.truncatingRemainder(dividingBy: 60))
        return String(format: "%d:%02d", minutes, secs)
    }
}
