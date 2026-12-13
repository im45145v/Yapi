import Foundation

/// Pure Foundation rules behind the companion pet, so LogicChecks can run
/// them on any machine. The pet rewards effort, naps while you are away and
/// is glad when you come back. Nothing here decays, counts down or scolds.
enum CompanionLogic {

    // MARK: - Away, napping and the greeting

    /// What the pet is doing because of time away. Never sad, never gone.
    enum Presence: String, Equatable {
        /// Around and calm.
        case awake
        /// You have been away a while: curled up, still here.
        case napping
        /// The first visit after a nap: happy to see you.
        case greeting
    }

    /// Away this long and the pet takes a nap.
    static let napAfter: TimeInterval = 3 * 3600
    /// Across midnight, a shorter gap already counts as overnight.
    static let overnightAfter: TimeInterval = 3600

    /// `.napping` when you have been away for a few hours, or since before
    /// midnight (and at least an hour). Otherwise `.awake`. A first launch
    /// with no earlier visit is `.awake`.
    static func mood(lastSeen: Date?, now: Date, calendar: Calendar) -> Presence {
        guard let lastSeen, now > lastSeen else { return .awake }
        let gap = now.timeIntervalSince(lastSeen)
        if gap >= napAfter { return .napping }
        if gap >= overnightAfter && !calendar.isDate(lastSeen, inSameDayAs: now) { return .napping }
        return .awake
    }

    /// What a visit (opening the menu bar window or the main window) shows.
    /// `.greeting` only when the pet was napping; the caller then stores `now`
    /// as the last visit, so the next visit soon after is plain `.awake`.
    static func visit(lastSeen: Date?, now: Date, calendar: Calendar) -> Presence {
        mood(lastSeen: lastSeen, now: now, calendar: calendar) == .napping ? .greeting : .awake
    }

    /// Whether the welcome back card should make the pet say hello. Once per
    /// return: not while a hello is already on its way or showing, and not
    /// again within a nap's length of the last hello (opening Today again,
    /// or the menu bar having said it first).
    static func greetsOnReturn(lastGreeting: Date?, greetingUnderway: Bool, now: Date) -> Bool {
        if greetingUnderway { return false }
        guard let lastGreeting else { return true }
        return now.timeIntervalSince(lastGreeting) >= napAfter
    }

    // MARK: - Effort

    /// Effort behind one finished task. Hard tasks and tasks you kept coming
    /// back to weigh more. Always at least 1, never negative, and never
    /// based on how many things were done in total.
    static func effortPoints(isHard: Bool, returnCount: Int) -> Int {
        let returns = min(max(returnCount, 0), 5)
        return 1 + (isHard ? 2 : 0) + returns
    }

    /// How big the pet's reaction is.
    enum Cheer: String, Equatable {
        case small, warm, big

        var seconds: TimeInterval {
            switch self {
            case .small: return 1.5
            case .warm: return 3
            case .big: return 5
            }
        }

        var message: String {
            switch self {
            case .small: return Copy.petCheering
            case .warm: return Copy.petCheerWarm
            case .big: return Copy.petCheerBig
            }
        }
    }

    static func cheer(forEffort points: Int) -> Cheer {
        if points >= 3 { return .big }
        if points == 2 { return .warm }
        return .small
    }

    // MARK: - Cumulative tally (only ever grows)

    /// Things done and times you came back, counted since the start. Never
    /// resets, never goes down, and nothing in it can be "missed".
    struct Tally: Equatable, Codable {
        var doneTotal: Int = 0
        var cameBackTotal: Int = 0

        /// Adds finished things. A negative or zero amount changes nothing.
        func addingDone(_ count: Int = 1) -> Tally {
            Tally(doneTotal: doneTotal + max(count, 0), cameBackTotal: cameBackTotal)
        }

        /// Adds times you came back. A negative or zero amount changes nothing.
        func addingCameBack(_ count: Int = 1) -> Tally {
            Tally(doneTotal: doneTotal, cameBackTotal: cameBackTotal + max(count, 0))
        }

        /// The larger of each count, so merging can only keep or raise them.
        func merged(with other: Tally) -> Tally {
            Tally(doneTotal: max(doneTotal, other.doneTotal),
                  cameBackTotal: max(cameBackTotal, other.cameBackTotal))
        }

        var isEmpty: Bool { doneTotal <= 0 && cameBackTotal <= 0 }
    }

    /// Plain words, for example "142 things done, came back 37 times".
    /// nil while there is nothing to show yet.
    static func tallyLine(_ tally: Tally) -> String? {
        let done = max(tally.doneTotal, 0)
        let back = max(tally.cameBackTotal, 0)
        if done == 0 && back == 0 { return nil }
        if done == 0 {
            return back == 1 ? Copy.petTallyOnlyBackOne : String(format: Copy.petTallyOnlyBackMany, back)
        }
        let donePart = done == 1 ? Copy.petTallyDoneOne : String(format: Copy.petTallyDoneMany, done)
        if back == 0 { return donePart }
        let backPart = back == 1 ? Copy.petTallyBackOne : String(format: Copy.petTallyBackMany, back)
        return donePart + Copy.petTallyJoin + backPart
    }

    // MARK: - Novelty

    /// Small, gentle things the pet does while idle. A new one each day.
    enum IdleBehaviour: String, CaseIterable, Equatable, Hashable {
        case stretching, watchingClouds, humming, tidyingWhiskers
        case sunPatch, leaf, purring, dustSpeck

        var line: String {
            switch self {
            case .stretching: return Copy.petIdleStretch
            case .watchingClouds: return Copy.petIdleClouds
            case .humming: return Copy.petIdleHum
            case .tidyingWhiskers: return Copy.petIdleWhiskers
            case .sunPatch: return Copy.petIdleSunPatch
            case .leaf: return Copy.petIdleLeaf
            case .purring: return Copy.petIdlePurr
            case .dustSpeck: return Copy.petIdleDust
            }
        }
    }

    /// Even days pick from one group and odd days from the other, so the
    /// behaviour always changes from one day to the next.
    static let evenDayBehaviours: [IdleBehaviour] = [.stretching, .watchingClouds, .humming, .tidyingWhiskers]
    static let oddDayBehaviours: [IdleBehaviour] = [.sunPatch, .leaf, .purring, .dustSpeck]

    /// The same behaviour all day for a given seed, a different one tomorrow.
    /// Deterministic (no random state), so a relaunch shows the same one.
    static func novelty(seed: UInt64, dayIndex: Int) -> IdleBehaviour {
        let isEven = ((dayIndex % 2) + 2) % 2 == 0
        let group = isEven ? evenDayBehaviours : oddDayBehaviours
        let hash = mix(seed ^ mix(UInt64(bitPattern: Int64(dayIndex))))
        return group[Int(hash % UInt64(group.count))]
    }

    /// Whole days since 1 January 1970 in the given calendar, counted by
    /// calendar day (so the whole of one local day shares an index).
    static func dayIndex(for date: Date, calendar: Calendar) -> Int {
        let epoch = calendar.startOfDay(for: Date(timeIntervalSince1970: 0))
        return calendar.dateComponents([.day], from: epoch, to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// SplitMix64 finaliser: a stable hash that is the same on every run.
    static func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
