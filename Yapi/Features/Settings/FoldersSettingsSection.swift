import SwiftUI
import SwiftData

/// Settings > Folders: his folders in order, with a way to add, edit, reorder
/// and remove them. Inbox is always last and can't be removed.
struct FoldersSettingsSection: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]
    @State private var editing: FolderEditorSheet.Mode?
    @State private var pendingRemoval: Folder?
    @State private var message: String?
    /// Words Yapi learned from his folder changes (FolderLearning).
    @State private var learnedWords = FolderLearning.learnedCount()

    var body: some View {
        Section(Copy.foldersSection) {
            Text(Copy.foldersHelp)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            ForEach(folders) { folder in
                row(folder)
            }

            HStack {
                Button {
                    editing = .new
                } label: {
                    Label(Copy.foldersAdd, systemImage: "plus")
                }
                .disabled(!FolderRules.canAdd(count: folders.count))
                if !FolderRules.canAdd(count: folders.count) {
                    Text(Copy.foldersLimit)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }

            if let message {
                Text(message)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.warm)
            }

            HStack {
                Text(FolderLearning.summary(count: learnedWords))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                Button(Copy.folderLearningForget) {
                    FolderLearning.forget()
                    learnedWords = 0
                }
                .disabled(learnedWords == 0)
                .help(Copy.folderLearningForgetHelp)
            }
        }
        .onAppear { learnedWords = FolderLearning.learnedCount() }
        // A dotted key doesn't update @AppStorage from elsewhere, so listen.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let count = FolderLearning.learnedCount()
            if count != learnedWords { learnedWords = count }
        }
        .sheet(item: $editing, onDismiss: removePending) { mode in
            FolderEditorSheet(mode: mode) { folder in pendingRemoval = folder }
        }
    }

    private func row(_ folder: Folder) -> some View {
        let movable = folders.filter { !$0.isInbox }
        let position = movable.firstIndex(where: { $0.id == folder.id })
        return HStack(spacing: 10) {
            Image(systemName: folder.iconName)
                .foregroundStyle(Color(hex: folder.colorHex))
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(folder.name)
                Text(folder.isInbox ? Copy.foldersInboxNote : FolderRules.keywordCountText(folder.keywords.count))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            if let position {
                Button {
                    move(folder, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.plain)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .disabled(position == 0)
                .help(Copy.foldersMoveUp)
                .accessibilityLabel(Copy.foldersMoveUp)
                Button {
                    move(folder, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.plain)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .disabled(position == movable.count - 1)
                .help(Copy.foldersMoveDown)
                .accessibilityLabel(Copy.foldersMoveDown)
            }
            Button(Copy.foldersEdit) { editing = .edit(folder) }
        }
    }

    /// Removal happens after the sheet has closed, so no view is still
    /// reading the folder when it leaves the store.
    private func removePending() {
        guard let folder = pendingRemoval else { return }
        pendingRemoval = nil
        do {
            try FolderStore.remove(folder, context: modelContext)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func move(_ folder: Folder, by step: Int) {
        do {
            try FolderStore.move(folder, by: step, context: modelContext)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Add or edit one folder: name, colour, icon, the words that point to it,
/// and a "try a note" line that shows where a sample capture would go.
struct FolderEditorSheet: View {
    enum Mode: Identifiable {
        case new
        case edit(Folder)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let folder): return folder.id.uuidString
            }
        }
    }

    let mode: Mode
    /// Asks the settings list to remove the folder once this sheet is closed.
    var onRemove: (Folder) -> Void = { _ in }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    @State private var name = ""
    @State private var colorHex = FolderRules.palette[4]
    @State private var iconName = FolderRules.icons[0]
    @State private var keywordsText = ""
    @State private var sample = ""
    @State private var problem: String?
    @State private var askRemove = false
    @State private var loaded = false
    @State private var originalName = ""
    @State private var removeMessage = ""

    private var folder: Folder? {
        if case .edit(let f) = mode { return f }
        return nil
    }

    private var isInbox: Bool { folder?.isInbox ?? false }

    private var keywords: [String] { FolderRules.parseKeywords(keywordsText) }

    private var draft: FolderSeed {
        FolderSeed(name: FolderRules.cleanName(name), colorHex: colorHex, iconName: iconName,
                   keywords: isInbox ? [] : keywords, sortOrder: folder?.sortOrder ?? 98, modelKey: folder?.modelKey)
    }

    private var others: [FolderSeed] {
        folders.filter { $0.id != folder?.id }.map(\.seed)
    }

    private var nameProblem: FolderNameProblem? {
        guard !isInbox else { return nil }
        return FolderRules.problem(with: name, existing: others.map(\.name), renaming: folder?.name)
    }

    private var renamed: Bool {
        guard let folder, !isInbox else { return false }
        let clean = FolderRules.cleanName(name)
        return !clean.isEmpty && clean != folder.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(folder == nil ? Copy.folderEditorNewTitle : Copy.folderEditorEditTitle)
                .font(DesignTokens.Typography.title3)

            field(Copy.folderNameLabel) {
                TextField(Copy.folderNamePlaceholder, text: $name)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isInbox)
                if isInbox {
                    caption(Copy.folderInboxFixed)
                } else if !name.isEmpty, let nameProblem {
                    caption(nameProblem.message, warm: true)
                } else if renamed {
                    caption(Copy.folderRenameNote)
                }
            }

            field(Copy.folderColourLabel) {
                HStack(spacing: 8) {
                    ForEach(FolderRules.palette, id: \.self) { hex in
                        Button {
                            colorHex = hex
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Circle()
                                        .strokeBorder(DesignTokens.Colors.textPrimary.opacity(hex == colorHex ? 0.7 : 0), lineWidth: 2)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(format: Copy.a11yColourNumber, (FolderRules.palette.firstIndex(of: hex) ?? 0) + 1))
                        .accessibilityAddTraits(hex == colorHex ? AccessibilityTraits.isSelected : [])
                    }
                }
                .padding(.vertical, 3)
            }

            field(Copy.folderIconLabel) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 6), count: 9), alignment: .leading, spacing: 6) {
                    ForEach(FolderRules.icons, id: \.self) { icon in
                        Button {
                            iconName = icon
                        } label: {
                            Image(systemName: icon)
                                .frame(width: 26, height: 26)
                                .foregroundStyle(icon == iconName ? Color(hex: colorHex) : DesignTokens.Colors.textSecondary)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color(hex: colorHex).opacity(icon == iconName ? 0.18 : 0))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(icon == iconName ? AccessibilityTraits.isSelected : [])
                    }
                }
            }

            if !isInbox {
                field(Copy.folderWordsLabel) {
                    TextField(Copy.folderWordsPlaceholder, text: $keywordsText, axis: .vertical)
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                    caption(Copy.folderWordsHelp)
                    ForEach(Array(sharedByFolder.enumerated()), id: \.offset) { _, item in
                        caption(String(format: Copy.folderWordsShared, item.folder, item.words))
                    }
                }

                field(Copy.folderTryLabel) {
                    TextField(Copy.folderTryPlaceholder, text: $sample)
                        .textFieldStyle(.roundedBorder)
                    if !sample.trimmingCharacters(in: .whitespaces).isEmpty {
                        let target = FolderRules.preview(sample, draft: draft, replacing: folder?.name, catalog: folders.map(\.seed))
                        let isThis = target == FolderRules.previewName(for: draft)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(isThis ? Color(hex: colorHex) : DesignTokens.Colors.folder(target))
                                .frame(width: 7, height: 7)
                            Text(String(format: Copy.folderTryResult, target))
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                    }
                }
            }

            if let problem {
                caption(problem, warm: true)
            }

            HStack {
                if folder != nil, !isInbox {
                    Button(Copy.folderRemove) {
                        removeMessage = currentRemoveMessage()
                        askRemove = true
                    }
                }
                Spacer()
                Button(Copy.cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(Copy.save, action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(nameProblem != nil)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear(perform: load)
        .confirmationDialog(String(format: Copy.folderRemoveTitle, originalName), isPresented: $askRemove) {
            Button(Copy.folderRemoveConfirm, action: remove)
            Button(Copy.cancel, role: .cancel) {}
        } message: {
            Text(removeMessage)
        }
    }

    /// Shared words grouped per folder: ("Work", "interview, job").
    private var sharedByFolder: [(folder: String, words: String)] {
        let pairs = FolderRules.sharedWords(keywords, others: others)
        var order: [String] = []
        var grouped: [String: [String]] = [:]
        for pair in pairs {
            if grouped[pair.folder] == nil { order.append(pair.folder) }
            grouped[pair.folder, default: []].append(pair.word)
        }
        return order.map { name in (folder: name, words: grouped[name, default: []].joined(separator: ", ")) }
    }

    private func currentRemoveMessage() -> String {
        let counts = FolderStore.contents(of: originalName, context: modelContext)
        return FolderRules.removeMessage(tasks: counts.tasks, habits: counts.habits)
    }

    @ViewBuilder
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            content()
        }
    }

    private func caption(_ text: String, warm: Bool = false) -> some View {
        Text(text)
            .font(DesignTokens.Typography.caption)
            .foregroundStyle(warm ? DesignTokens.Colors.warm : DesignTokens.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let folder {
            originalName = folder.name
            name = folder.name
            colorHex = folder.colorHex
            iconName = folder.iconName
            keywordsText = FolderRules.keywordsText(folder.keywords)
        } else {
            // A colour nobody uses yet, if there is one.
            let used = Set(folders.map { $0.colorHex.uppercased() })
            colorHex = FolderRules.palette.first { !used.contains($0.uppercased()) } ?? FolderRules.palette[4]
        }
    }

    private func save() {
        do {
            if let folder {
                try FolderStore.update(folder, name: name, colorHex: colorHex, iconName: iconName, keywords: keywords, context: modelContext)
            } else {
                try FolderStore.add(name: name, colorHex: colorHex, iconName: iconName, keywords: keywords, context: modelContext)
            }
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func remove() {
        guard let folder else { return }
        onRemove(folder)
        dismiss()
    }
}
