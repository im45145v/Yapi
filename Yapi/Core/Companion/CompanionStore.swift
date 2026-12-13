import Foundation

/// Where the pet keeps its few numbers: UserDefaults on this Mac only.
/// Keys have no dots so `@AppStorage` notices changes made here.
enum CompanionStore {
    static let doneTotalKey = "yapiPetDoneTotal"
    static let cameBackTotalKey = "yapiPetCameBackTotal"
    static let lastSeenKey = "yapiPetLastSeen"
    static let noveltySeedKey = "yapiPetNoveltySeed"

    private static var defaults: UserDefaults { .standard }

    /// The cumulative tally. Setting it can only keep or raise each count.
    static var tally: CompanionLogic.Tally {
        get {
            CompanionLogic.Tally(doneTotal: defaults.integer(forKey: doneTotalKey),
                                 cameBackTotal: defaults.integer(forKey: cameBackTotalKey))
        }
        set {
            let kept = tally.merged(with: newValue)
            defaults.set(kept.doneTotal, forKey: doneTotalKey)
            defaults.set(kept.cameBackTotal, forKey: cameBackTotalKey)
        }
    }

    /// Delete all data, chosen by him in Settings: the tally and the last
    /// visit go with everything else. Never called by time passing, so the
    /// pet still never decays. The novelty seed is not his data and stays.
    static func forgetAll() {
        defaults.removeObject(forKey: doneTotalKey)
        defaults.removeObject(forKey: cameBackTotalKey)
        defaults.removeObject(forKey: lastSeenKey)
    }

    static func recordDone() { tally = tally.addingDone() }
    static func recordCameBack() { tally = tally.addingCameBack() }

    /// The last time you looked at Yapi (menu bar window or main window).
    static var lastSeen: Date? {
        get { defaults.object(forKey: lastSeenKey) as? Date }
        set { defaults.set(newValue, forKey: lastSeenKey) }
    }

    /// A per-Mac seed so the daily idle behaviour differs between people,
    /// picked once and kept.
    static var noveltySeed: UInt64 {
        var raw = defaults.integer(forKey: noveltySeedKey)
        if raw == 0 {
            raw = Int.random(in: 1...Int.max)
            defaults.set(raw, forKey: noveltySeedKey)
        }
        return UInt64(bitPattern: Int64(raw))
    }
}
