import SwiftUI
import SwiftData

/// One calm list of tasks, next to Today and Calendar. Opened on purpose
/// (sidebar, menu bar, yapi://list). Filters stay few: what's open, today,
/// upcoming, any time, resting, done; plus folder and a search.
/// Older open tasks sit under "From earlier days", never "overdue".
struct TaskListView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var companion: CompanionService

    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    enum Filter: String, CaseIterable, Identifiable {
        case open, today, upcoming, anyTime, resting, done
        var id: String { rawValue }
        var title: String {
            switch self {
            case .open: return Copy.listOpen
            case .today: return Copy.listToday
            case .upcoming: return Copy.listUpcoming
            case .anyTime: return Copy.listAnyTime
            case .resting: return Copy.listResting
            case .done: return Copy.listDone
            }
        }
    }

    @State private var filter: Filter = .open
    @State private var folder: String?
    @State private var search = ""

    private struct ListGroup: Identifiable {
        let id: String
        let title: String
        var subtitle: String? = nil
        let items: [TaskItem]
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let groups = grouped(now: context.date)
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    header
                    controls
                    if groups.isEmpty {
                        CalmEmptyState(icon: "checkmark.circle", title: Copy.listEmpty, message: Copy.listEmptyHint)
                            .padding(.top, DesignTokens.Spacing.xl)
                    } else {
                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                SectionHeader(title: group.title, subtitle: group.subtitle)
                                VStack(spacing: 2) {
                                    ForEach(group.items) { task in
                                        ListTaskRow(task: task, now: context.date)
                                    }
                                }
                                .glassCard(radius: DesignTokens.CornerRadius.md, padding: 6)
                            }
                        }
                    }
                }
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var openCount: Int { tasks.filter { !$0.completed && !$0.isResting }.count }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.listTitle)
                    .font(DesignTokens.Typography.hero)
                Text(String(format: Copy.listCount, openCount))
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Button {
                AppDelegate.shared?.showCapturePanel()
            } label: {
                Label(Copy.menuBarQuickCapture, systemImage: "plus")
            }
            .buttonStyle(SoftButtonStyle())
            .help(String(format: Copy.captureHotkeyHintFormat, HotkeyShortcut.current.display))
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Picker("", selection: $filter) {
                ForEach(Filter.allCases) { f in Text(f.title).tag(f) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 460)

            HStack(spacing: DesignTokens.Spacing.sm) {
                Menu {
                    Button(Copy.listAllFolders) { folder = nil }
                    Divider()
                    ForEach(folders) { f in
                        Button(f.name) { folder = f.name }
                    }
                    Divider()
                    SettingsLink {
                        Text(Copy.foldersEditInSettings)
                    }
                } label: {
                    Label(folder ?? Copy.listAllFolders, systemImage: "folder")
                        .font(DesignTokens.Typography.callout)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .onChange(of: folders.map(\.name)) { _, names in
                    // A renamed or removed folder: show everything again.
                    if let current = folder, !names.contains(where: { $0.caseInsensitiveCompare(current) == .orderedSame }) {
                        folder = nil
                    }
                }

                TextField(Copy.listSearch, text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Grouping

    private func matches(_ task: TaskItem) -> Bool {
        if let folder {
            let name = task.inferredFolder ?? Folder.inboxName
            if name.caseInsensitiveCompare(folder) != .orderedSame { return false }
        }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty, !task.title.localizedCaseInsensitiveContains(q), !task.rawInput.localizedCaseInsensitiveContains(q) {
            return false
        }
        return true
    }

    private func grouped(now: Date) -> [ListGroup] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let base = tasks.filter(matches)
        let open = base.filter { !$0.completed && !$0.isResting }

        func byTime(_ a: TaskItem, _ b: TaskItem) -> Bool {
            switch (a.scheduledTime, b.scheduledTime) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.createdAt > b.createdAt
            }
        }

        switch filter {
        case .done:
            let done = base.filter(\.completed).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
            let days = Dictionary(grouping: done.prefix(100)) { cal.startOfDay(for: $0.completedAt ?? $0.createdAt) }
            return days.keys.sorted(by: >).map { day in
                ListGroup(id: "done-\(day.timeIntervalSince1970)", title: Format.when(day: day, time: nil, now: now) ?? Format.day(day), items: days[day] ?? [])
            }
        case .resting:
            let resting = base.filter { !$0.completed && $0.isResting }
            return resting.isEmpty ? [] : [ListGroup(id: "resting", title: Copy.listResting, items: resting)]
        case .anyTime:
            let any = open.filter { $0.day == nil }
            return any.isEmpty ? [] : [ListGroup(id: "any", title: Copy.listAnyTime, items: any)]
        case .today:
            let t = open.filter { $0.isOn(day: today) }.sorted(by: byTime)
            return t.isEmpty ? [] : [ListGroup(id: "today", title: Copy.listToday, items: t)]
        case .upcoming:
            let up = open.filter { ($0.day ?? .distantPast) > today }.sorted(by: byTime)
            return dayGroups(up, now: now)
        case .open:
            var out: [ListGroup] = []
            let earlier = open.filter { ($0.day ?? today) < today }.sorted(by: byTime)
            if !earlier.isEmpty {
                out.append(ListGroup(id: "earlier", title: Copy.listEarlier, subtitle: Copy.listEarlierHint, items: earlier))
            }
            let todays = open.filter { $0.isOn(day: today) }.sorted(by: byTime)
            if !todays.isEmpty { out.append(ListGroup(id: "today", title: Copy.listToday, items: todays)) }
            out.append(contentsOf: dayGroups(open.filter { ($0.day ?? .distantPast) > today }.sorted(by: byTime), now: now))
            let any = open.filter { $0.day == nil }
            if !any.isEmpty { out.append(ListGroup(id: "any", title: Copy.listAnyTime, items: any)) }
            return out
        }
    }

    private func dayGroups(_ items: [TaskItem], now: Date) -> [ListGroup] {
        let cal = Calendar.current
        let days = Dictionary(grouping: items) { cal.startOfDay(for: $0.day ?? now) }
        return days.keys.sorted().map { day in
            ListGroup(id: "d-\(day.timeIntervalSince1970)", title: Format.when(day: day, time: nil, now: now) ?? Format.day(day), items: days[day] ?? [])
        }
    }
}

/// One compact row: check, title, when, folder. Right-click has the usual
/// task menu (focus, later, tomorrow, rest, delete).
struct ListTaskRow: View {
    let task: TaskItem
    let now: Date
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var companion: CompanionService
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(DesignTokens.Animation.gentle) {
                    if task.completed {
                        task.reopen()
                    } else {
                        task.complete()
                        companion.reactToTaskCompletion(task)
                    }
                }
                if task.completed {
                    NotificationService.shared.cancelReminders(for: task)
                } else {
                    NotificationService.shared.scheduleReminders(for: task)
                }
                try? modelContext.save()
            } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.Colors.success)
            }
            .buttonStyle(.plain)
            .help(task.completed ? Copy.listReopen : Copy.taskComplete)
            .accessibilityLabel(task.completed ? Copy.listReopen : Copy.taskComplete)

            Circle()
                .fill(DesignTokens.Colors.folder(task.inferredFolder))
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(task.completed ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityValue(task.completed ? Copy.a11yDone : "")
                if !task.completed, let caption = task.methodsCaption {
                    Text(caption)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if !task.people.isEmpty {
                Text(task.people.map(\.name).joined(separator: ", "))
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if task.remindMe && !task.completed {
                Image(systemName: "bell")
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .accessibilityLabel(Copy.a11yReminderOn)
            }
            if let when = Format.when(day: task.scheduledDate, time: task.scheduledTime, now: now) {
                Text(when)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Text(task.inferredFolder ?? Folder.inboxName)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .frame(minWidth: 60, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.05 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help(task.rawInput.isEmpty ? task.title : String(format: Copy.taskYouSaid, task.rawInput))
        .taskContextMenu(task)
    }
}
