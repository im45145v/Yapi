import Foundation

/// The global capture shortcut as Carbon wants it: a virtual key code and a
/// Carbon modifier mask. Foundation only, so LogicChecks can run it on Linux.
/// The AppKit side (Settings) turns NSEvent flags into these bits, and
/// AppDelegate hands them to RegisterEventHotKey.
struct HotkeyShortcut: Equatable {
    var keyCode: UInt32
    var modifiers: UInt32

    // Carbon modifier bits (Events.h), as plain numbers so this file needs no Carbon.
    static let commandBit: UInt32 = 0x0100
    static let shiftBit: UInt32 = 0x0200
    static let optionBit: UInt32 = 0x0800
    static let controlBit: UInt32 = 0x1000
    static let allModifierBits: UInt32 = commandBit | shiftBit | optionBit | controlBit
    /// At least one of these must be held, so typing never triggers capture.
    static let requiredModifierBits: UInt32 = commandBit | optionBit | controlBit

    /// kVK_Space with Command and Shift.
    static let spaceKeyCode: UInt32 = 49
    static let escapeKeyCode: UInt32 = 53
    static let `default` = HotkeyShortcut(keyCode: spaceKeyCode, modifiers: commandBit | shiftBit)

    // UserDefaults keys.
    static let keyCodeKey = "yapi.hotkey.keyCode"
    static let modifiersKey = "yapi.hotkey.modifiers"

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // MARK: - Validation

    enum Problem: Equatable {
        /// No ⌘, ⌥ or ⌃ (a plain key, or Shift and a key).
        case needsModifier
        /// The key itself is a modifier (⌘, ⇧, ⌥, ⌃, Caps Lock, fn).
        case modifierKeyOnly
        /// Escape is how recording is cancelled.
        case reservedKey
        /// Bits outside ⌘ ⇧ ⌥ ⌃, or a key code out of range.
        case unknown
    }

    /// Virtual key codes of the modifier keys themselves (54...63).
    static let modifierKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    var problem: Problem? {
        if keyCode > 127 || modifiers & ~Self.allModifierBits != 0 { return .unknown }
        if Self.modifierKeyCodes.contains(keyCode) { return .modifierKeyOnly }
        if keyCode == Self.escapeKeyCode { return .reservedKey }
        if modifiers & Self.requiredModifierBits == 0 { return .needsModifier }
        return nil
    }

    var isValid: Bool { problem == nil }

    // MARK: - Safe as a global shortcut

    /// Keys that type a character: letters, digits and punctuation in the
    /// main block (ANSI and ISO), plus the keypad's characters.
    static let characterKeyCodes: Set<UInt32> = Set<UInt32>(0...35)
        .union(Set<UInt32>(37...47))
        .union([50, 65, 67, 69, 75, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92])

    /// Keys apps use with ⌘ for editing and moving around text: Return, Tab,
    /// Delete, Forward Delete, Home, End, Page Up, Page Down, keypad Enter, arrows.
    static let editingKeyCodes: Set<UInt32> = [36, 48, 51, 117, 115, 119, 116, 121, 76, 123, 124, 125, 126]

    /// True when this pair would take a key away from every app: ⌘ (or ⇧⌘)
    /// with a letter, digit, punctuation, Tab or an editing key (⌘V, ⌘Q, ⌘W),
    /// or ⌥ (or ⇧⌥) with a key that types a character (⌥E types an accent).
    /// Adding ⌃, or ⌥ to ⌘, makes it fine.
    static func clashesWithTyping(keyCode: UInt32, modifiers: UInt32) -> Bool {
        let held = modifiers & allModifierBits
        if held == commandBit || held == commandBit | shiftBit {
            return characterKeyCodes.contains(keyCode) || editingKeyCodes.contains(keyCode)
        }
        if held == optionBit || held == optionBit | shiftBit {
            return characterKeyCodes.contains(keyCode) || keyCode == spaceKeyCode
        }
        return false
    }

    /// The rule for taking a recorded key press as the new capture shortcut:
    /// a valid pair that doesn't clash with typing.
    static func isAcceptable(keyCode: UInt32, modifiers: UInt32) -> Bool {
        HotkeyShortcut(keyCode: keyCode, modifiers: modifiers).isValid
            && !clashesWithTyping(keyCode: keyCode, modifiers: modifiers)
    }

    /// Same rule for this shortcut.
    var isAcceptable: Bool { Self.isAcceptable(keyCode: keyCode, modifiers: modifiers) }

    // MARK: - Modifiers <-> symbols

    /// Apple's order for showing modifiers: ⌃ ⌥ ⇧ ⌘.
    static let modifierSymbols: [(bit: UInt32, symbol: String)] = [
        (controlBit, "⌃"),
        (optionBit, "⌥"),
        (shiftBit, "⇧"),
        (commandBit, "⌘")
    ]

    /// Carbon mask from which modifier keys are held.
    static func carbonModifiers(command: Bool, option: Bool, control: Bool, shift: Bool) -> UInt32 {
        var mask: UInt32 = 0
        if command { mask |= commandBit }
        if option { mask |= optionBit }
        if control { mask |= controlBit }
        if shift { mask |= shiftBit }
        return mask
    }

    /// Carbon mask from symbols like "⌘⇧" (any order). Other characters are ignored.
    static func carbonModifiers(fromSymbols symbols: String) -> UInt32 {
        var mask: UInt32 = 0
        for (bit, symbol) in modifierSymbols where symbols.contains(symbol) {
            mask |= bit
        }
        return mask
    }

    /// The held modifiers as symbols, in Apple's order.
    static func modifierDisplay(_ mask: UInt32) -> String {
        modifierSymbols.filter { mask & $0.bit != 0 }.map { $0.symbol }.joined()
    }

    // MARK: - Key names

    /// Names for common virtual key codes (ANSI layout).
    static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete",
        53: "Esc",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]

    static func keyName(_ keyCode: UInt32) -> String {
        keyNames[keyCode] ?? "Key \(keyCode)"
    }

    /// For example "⇧⌘Space" or "⌃⌥K".
    var display: String {
        Self.modifierDisplay(modifiers) + Self.keyName(keyCode)
    }

    // MARK: - Storage

    /// The two numbers to store.
    var encoded: (keyCode: UInt32, modifiers: UInt32) { (keyCode, modifiers) }

    /// A stored pair back into a shortcut. Missing or unusable values give the default.
    static func decode(keyCode: UInt32?, modifiers: UInt32?) -> HotkeyShortcut {
        guard let keyCode, let modifiers else { return .default }
        let shortcut = HotkeyShortcut(keyCode: keyCode, modifiers: modifiers)
        return shortcut.isValid ? shortcut : .default
    }

    static func load(from defaults: UserDefaults) -> HotkeyShortcut {
        func number(_ key: String) -> UInt32? {
            let raw = defaults.object(forKey: key)
            let value: Int64
            if let i = raw as? Int {
                value = Int64(i)
            } else if let n = raw as? NSNumber {
                value = n.int64Value
            } else {
                return nil
            }
            guard value >= 0, value <= Int64(UInt32.max) else { return nil }
            return UInt32(value)
        }
        return decode(keyCode: number(keyCodeKey), modifiers: number(modifiersKey))
    }

    /// Saves the pair. The default is saved as "nothing stored".
    func save(to defaults: UserDefaults) {
        if self == .default {
            defaults.removeObject(forKey: Self.keyCodeKey)
            defaults.removeObject(forKey: Self.modifiersKey)
        } else {
            defaults.set(Int(keyCode), forKey: Self.keyCodeKey)
            defaults.set(Int(modifiers), forKey: Self.modifiersKey)
        }
    }

    /// What is stored now (the default when nothing is).
    static var current: HotkeyShortcut { load(from: .standard) }

    // MARK: - At launch

    /// The shortcut that works after launch: the saved one if it is safe and
    /// `register` takes it, else the default if that is different and taken.
    /// nil when neither registered, so the menu and Settings show none rather
    /// than a key that does nothing. `register` tries one and says if it worked.
    static func pickAtLaunch(saved: HotkeyShortcut, register: (HotkeyShortcut) -> Bool) -> HotkeyShortcut? {
        if saved.isAcceptable, register(saved) { return saved }
        if saved != .default, register(.default) { return .default }
        return nil
    }
}
