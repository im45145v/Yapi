import SwiftUI
import SwiftData

// Optional companion pet. Simple moods only.
// NEVER decays, never gets sad, never leaves, never punishes.
// The rules (napping, effort, tally, daily novelty) live in
// Core/Companion/CompanionLogic.swift.

enum PetMood: String {
    case idle, curious, working, happy, napping, greeting

    /// The pet's mood as a small SF Symbol worn beside the cat, so the
    /// face needs no emoji. Idle shows the cat alone.
    var badgeSymbol: String? {
        switch self {
        case .idle: return nil
        case .curious: return "questionmark"
        case .working: return "pencil"
        case .happy: return "sparkles"
        case .napping: return "zzz"
        case .greeting: return "hand.wave.fill"
        }
    }

    var message: String {
        switch self {
        case .idle: return Copy.petIdle
        case .curious: return Copy.petCurious
        case .working: return Copy.petWorking
        case .happy: return Copy.petCheering
        case .napping: return Copy.petNapping
        case .greeting: return Copy.petGreeting
        }
    }
}

struct CompanionPetView: View {
    let mood: PetMood
    var showsMessage = true
    @State private var bob = false

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            PetFace(mood: mood, size: 54)
                .offset(y: bob ? -3 : 3)
                .animation(
                    DesignTokens.Animation.reduceMotion ? nil : .easeInOut(duration: 1.8).repeatForever(autoreverses: true),
                    value: bob
                )
                .accessibilityHidden(true)
            if showsMessage {
                Text(mood.message)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
        .onAppear { bob = true }
    }
}

/// The pet drawn with SF Symbols: a cat, with the mood as a small symbol at
/// its top right. Plain symbols follow the no-emoji rule and take the
/// system's light and dark colours.
struct PetFace: View {
    let mood: PetMood
    var size: CGFloat

    var body: some View {
        Image(systemName: "cat.fill")
            .font(.system(size: size * 0.8))
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .frame(width: size, height: size)
            .overlay(alignment: .topTrailing) {
                if let badge = mood.badgeSymbol {
                    Image(systemName: badge)
                        .font(.system(size: max(size * 0.32, 7), weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .offset(x: size * 0.12, y: -size * 0.08)
                }
            }
            .accessibilityHidden(true)
    }
}

/// "142 things done, came back 37 times". Only ever grows, so it never
/// shows anything missed. Hidden until there is something to show.
struct PetTallyLine: View {
    var asCard = false
    @AppStorage(CompanionStore.doneTotalKey) private var doneTotal = 0
    @AppStorage(CompanionStore.cameBackTotalKey) private var cameBackTotal = 0

    var body: some View {
        if let line = CompanionLogic.tallyLine(CompanionLogic.Tally(doneTotal: doneTotal, cameBackTotal: cameBackTotal)) {
            if asCard {
                Label(line, systemImage: "leaf")
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()
            } else {
                Text(line)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// App-wide pet state. Celebrates effort, naps while you are away, is glad
/// to see you, then goes back to calm.
final class CompanionService: ObservableObject {
    static let shared = CompanionService()
    static let enabledKey = "yapi.pet.enabled"

    @Published private(set) var currentMood: PetMood = .idle
    /// A reaction's own words (for example a bigger cheer for a hard task).
    @Published private(set) var messageOverride: String?
    private var resetWork: DispatchWorkItem?
    private var napTimer: Timer?
    /// The short nap beat before the hello is running. A second visit in that
    /// beat (menu bar and main window together) leaves it alone.
    private var greetingPending = false
    /// When the pet last said hello (after a nap or on the welcome back
    /// card), so a return gets one hello, not two. Only in memory.
    private var lastGreetingAt: Date?

    /// What the pet says right now. While idle it is today's small behaviour,
    /// which changes from day to day.
    var currentMessage: String {
        if let message = messageOverride { return message }
        if currentMood == .idle { return Self.idleLine(now: Date()) }
        return currentMood.message
    }

    static func idleLine(now: Date) -> String {
        let day = CompanionLogic.dayIndex(for: now, calendar: .current)
        return CompanionLogic.novelty(seed: CompanionStore.noveltySeed, dayIndex: day).line
    }

    // MARK: - Reactions

    func reactToTaskCompletion(_ task: TaskItem) {
        // Effort, not counts: hard things and things you kept coming back to
        // get the bigger reaction.
        let points = CompanionLogic.effortPoints(isHard: task.markedAsHard, returnCount: task.returnCount)
        let cheer = CompanionLogic.cheer(forEffort: points)
        markSeen()
        show(.happy, message: cheer.message, for: cheer.seconds)
    }

    /// A habit check-in: a small smile. Missed days never change the pet.
    func reactToHabit() { markSeen(); show(.happy, for: 1.5) }
    func reactToFocusStart() { markSeen(); show(.working, for: nil) }
    func reactToFocusEnd() { markSeen(); show(.happy, for: 4) }
    /// The welcome back card: the same hello as after a nap, once per
    /// return. Leaves a hello that is already on its way alone.
    func reactToReturn(now: Date = Date()) {
        let underway = greetingPending || currentMood == .greeting
        let greets = CompanionLogic.greetsOnReturn(lastGreeting: lastGreetingAt, greetingUnderway: underway, now: now)
        markSeen()
        guard greets, currentMood != .working else { return }
        lastGreetingAt = now
        show(.greeting, for: 6)
    }
    func rest() { show(.napping, for: nil) }

    // MARK: - Away and back

    /// Call when you look at Yapi (menu bar window or main window). After a
    /// nap the pet wakes and greets you once; otherwise it just notes the visit.
    func noteVisit(now: Date = Date()) {
        let presence = CompanionLogic.visit(lastSeen: CompanionStore.lastSeen, now: now, calendar: .current)
        CompanionStore.lastSeen = now
        // Mid focus session the pet keeps working beside you.
        guard currentMood != .working else { return }
        if presence == .greeting {
            // A short beat curled up, then glad to see you.
            show(.napping, for: nil)
            greetingPending = true
            lastGreetingAt = now
            let work = DispatchWorkItem { [weak self] in self?.show(.greeting, for: 6) }
            resetWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        } else if currentMood == .napping, !greetingPending {
            show(.idle, for: nil)
        }
    }

    /// Checks now and every few minutes whether you have been away long
    /// enough for a nap. Started once at launch. Never during a focus session.
    func startNapWatch() {
        checkNap()
        guard napTimer == nil else { return }
        napTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.checkNap()
        }
    }

    private func checkNap(now: Date = Date()) {
        guard currentMood != .working, currentMood != .napping, currentMood != .greeting else { return }
        if CompanionLogic.mood(lastSeen: CompanionStore.lastSeen, now: now, calendar: .current) == .napping {
            rest()
        }
    }

    private func markSeen() { CompanionStore.lastSeen = Date() }

    /// After Delete all data: back to calm, with nothing pending.
    func forgetAll() {
        resetWork?.cancel()
        resetWork = nil
        greetingPending = false
        lastGreetingAt = nil
        currentMood = .idle
        messageOverride = nil
    }

    // MARK: - Tally

    /// At launch: makes sure the tally is at least what the tasks themselves
    /// show (finished tasks, returns made), so tasks finished before the tally
    /// existed, or brought over from a backup, count too. Only ever raises it.
    static func syncTallyWithTasks(context: ModelContext) {
        guard let tasks = try? context.fetch(FetchDescriptor<TaskItem>()) else { return }
        var done = 0
        var cameBack = 0
        var marked = false
        for task in tasks {
            cameBack += max(task.returnCount, 0)
            if task.completed {
                done += 1
                if !task.countedInDoneTally {
                    task.countedInDoneTally = true
                    marked = true
                }
            }
        }
        CompanionStore.tally = CompanionStore.tally.merged(with: CompanionLogic.Tally(doneTotal: done, cameBackTotal: cameBack))
        if marked { try? context.save() }
    }

    // MARK: - Mood timing

    private func show(_ mood: PetMood, message: String? = nil, for seconds: TimeInterval?) {
        resetWork?.cancel()
        // Any new mood (the hello itself, or a cheer that cut in) ends the beat.
        greetingPending = false
        currentMood = mood
        messageOverride = message
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.currentMood = .idle
            self?.messageOverride = nil
        }
        resetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
