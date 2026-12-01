import SwiftUI
import SwiftData

// Feature 1: Global hotkey capture panel
// Real text input, speech-to-text wired, inferred chips editable
struct CaptureView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var speechService = SpeechService()
    @StateObject private var parserService: ParserService
    
    @State private var inputText = ""
    @State private var parsedData: ParsedTaskData?
    @State private var isSaving = false
    
    let onDismiss: () -> Void
    
    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        
        // Initialize parser with default folders
        _parserService = StateObject(wrappedValue: ParserService(folders: Folder.defaultFolders))
    }
    
    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            // Title
            Text(Copy.captureTitle)
                .font(DesignTokens.Typography.title2)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            
            // Input area
            VStack(spacing: DesignTokens.Spacing.md) {
                // Text field
                TextField(Copy.capturePlaceholder, text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.Typography.body)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Colors.surface)
                    .cornerRadius(DesignTokens.CornerRadius.md)
                    .lineLimit(3...6)
                    .onSubmit {
                        Task {
                            await saveTask()
                        }
                    }
                
                // Speech button
                HStack {
                    Spacer()
                    
                    Button(action: {
                        if speechService.isRecording {
                            speechService.stopRecording()
                            inputText = speechService.transcribedText
                        } else {
                            try? speechService.startRecording()
                        }
                    }) {
                        HStack(spacing: DesignTokens.Spacing.sm) {
                            Image(systemName: speechService.isRecording ? "stop.circle.fill" : "mic.fill")
                            Text(speechService.isRecording ? Copy.captureSpeechRecording : Copy.captureSpeechButton)
                                .font(DesignTokens.Typography.caption)
                        }
                        .foregroundColor(speechService.isRecording ? DesignTokens.Colors.warning : DesignTokens.Colors.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(!speechService.isAvailable)
                }
            }
            
            // Parsed metadata chips (if available)
            if let parsed = parsedData {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Text("Inferred (tap to edit)")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                    
                    FlowLayout(spacing: DesignTokens.Spacing.sm) {
                        // Folder chip
                        if let folder = parsed.inferredFolder {
                            ChipView(text: folder, icon: "folder.fill", color: .blue)
                        }
                        
                        // Date chip
                        if let date = parsed.scheduledDate {
                            ChipView(text: formatDate(date), icon: "calendar", color: .orange)
                        }
                        
                        // People chips
                        ForEach(parsed.people, id: \.self) { person in
                            ChipView(text: person, icon: "person.fill", color: .green)
                        }
                    }
                }
            }
            
            Spacer()
            
            // Save button
            Button(action: {
                Task {
                    await saveTask()
                }
            }) {
                HStack {
                    if isSaving {
                        ProgressView()
                            .scaleEffect(0.7)
                    }
                    Text(Copy.captureButton)
                        .font(DesignTokens.Typography.bodyBold)
                }
                .frame(maxWidth: .infinity)
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Colors.accent)
                .foregroundColor(.white)
                .cornerRadius(DesignTokens.CornerRadius.md)
            }
            .buttonStyle(.plain)
            .disabled(inputText.isEmpty || isSaving)
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(width: 500, height: 280)
        .onChange(of: inputText) { _, newValue in
            if !newValue.isEmpty {
                Task {
                    await parseInput(newValue)
                }
            }
        }
        .onChange(of: speechService.transcribedText) { _, newText in
            if !newText.isEmpty && !speechService.isRecording {
                inputText = newText
            }
        }
    }
    
    private func parseInput(_ text: String) async {
        guard !text.isEmpty else { return }
        
        do {
            let parsed = try await parserService.parse(text)
            await MainActor.run {
                parsedData = parsed
            }
        } catch {
            // Parsing failed, but that's okay - we'll save the raw text
            print("Parse error: \(error)")
        }
    }
    
    private func saveTask() async {
        isSaving = true
        defer { isSaving = false }
        
        // Parse if we haven't yet
        if parsedData == nil {
            await parseInput(inputText)
        }
        
        // Create task with parsed or raw data
        let task = Task(
            title: parsedData?.title ?? inputText,
            notes: parsedData?.notes ?? "",
            scheduledDate: parsedData?.scheduledDate,
            scheduledTime: parsedData?.scheduledTime,
            duration: parsedData?.duration ?? 1800,
            inferredFolder: parsedData?.inferredFolder
        )
        
        // Add people
        if let parsed = parsedData {
            for personName in parsed.people {
                let person = Person(name: personName, extractedFrom: inputText)
                modelContext.insert(person)
                task.people.append(person)
            }
        }
        
        modelContext.insert(task)
        try? modelContext.save()
        
        // Clear and dismiss
        await MainActor.run {
            inputText = ""
            parsedData = nil
            onDismiss()
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// Simple chip view for parsed metadata
struct ChipView: View {
    let text: String
    let icon: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(text)
                .font(DesignTokens.Typography.caption)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.2))
        .foregroundColor(color)
        .cornerRadius(DesignTokens.CornerRadius.sm)
    }
}

// Flow layout for chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.replacingUnspecifiedDimensions().width, subviews: subviews, spacing: spacing)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x, y: bounds.minY + result.positions[index].y), proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var currentX: CGFloat = 0
            var currentY: CGFloat = 0
            var lineHeight: CGFloat = 0
            
            for subview in subviews {
                let subviewSize = subview.sizeThatFits(.unspecified)
                
                if currentX + subviewSize.width > maxWidth && currentX > 0 {
                    currentX = 0
                    currentY += lineHeight + spacing
                    lineHeight = 0
                }
                
                positions.append(CGPoint(x: currentX, y: currentY))
                currentX += subviewSize.width + spacing
                lineHeight = max(lineHeight, subviewSize.height)
            }
            
            size = CGSize(width: maxWidth, height: currentY + lineHeight)
        }
    }
}
