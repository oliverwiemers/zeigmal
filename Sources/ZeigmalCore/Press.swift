import Foundation

public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = Modifiers(rawValue: 1)
    public static let option = Modifiers(rawValue: 2)
    public static let shift = Modifiers(rawValue: 4)
    public static let command = Modifiers(rawValue: 8)

    /// Glyphs in the order macOS menus use: ⌃⌥⇧⌘
    public var glyphs: [String] {
        var result: [String] = []
        if contains(.control) { result.append("⌃") }
        if contains(.option) { result.append("⌥") }
        if contains(.shift) { result.append("⇧") }
        if contains(.command) { result.append("⌘") }
        return result
    }
}

/// One key going down, already translated through the active keyboard layout.
public struct Press: Hashable, Sendable {
    public var modifiers: Modifiers
    /// Canonical name without modifiers: "a", "7", "return", "left", "f5".
    public var key: String
    /// What the same key gives with Shift, e.g. "/" for the 7 key on a German keyboard.
    public var shiftedKey: String?
    /// The characters this press types. Empty for shortcuts and for keys such as Return.
    public var text: String

    public init(modifiers: Modifiers = [], key: String, shiftedKey: String? = nil, text: String = "") {
        self.modifiers = modifiers
        self.key = key
        self.shiftedKey = shiftedKey
        self.text = text
    }

    public var isTyping: Bool { !text.isEmpty }

    /// Uses ⌃, ⌥ or ⌘ for something other than typing a character (⌥L types @ on a German layout).
    public var isModified: Bool { !isTyping && !modifiers.subtracting(.shift).isEmpty }

    /// Keycap labels, e.g. ["⇧", "⌘", "P"].
    public var caps: [String] { modifiers.glyphs + [KeyNames.label(for: key)] }

    /// The ways a keymap may spell this press. Menus write ⇧⌘7 on a German keyboard as ⌘/.
    var spellings: [KeyStroke] {
        var result = [KeyStroke(modifiers: modifiers, key: KeyNames.canonical(key) ?? key)]
        if modifiers.contains(.shift), let shiftedKey, shiftedKey.lowercased() != key {
            result.append(KeyStroke(
                modifiers: modifiers.subtracting(.shift), key: KeyNames.canonical(shiftedKey) ?? shiftedKey))
        }
        return result
    }
}

/// Modifiers plus key, as written in a keymap file.
public struct KeyStroke: Hashable, Sendable {
    public var modifiers: Modifiers
    public var key: String

    public init(modifiers: Modifiers, key: String) {
        self.modifiers = modifiers
        self.key = key
    }

    /// Parses "cmd+shift+p". Returns nil if a part is unknown.
    public init?(_ string: String) {
        var modifiers: Modifiers = []
        var key: String?
        for part in string.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init) {
            switch part {
            case "cmd", "command", "⌘": modifiers.insert(.command)
            case "shift", "⇧": modifiers.insert(.shift)
            case "opt", "option", "alt", "⌥": modifiers.insert(.option)
            case "ctrl", "control", "⌃": modifiers.insert(.control)
            default:
                guard key == nil, let name = KeyNames.canonical(part) else { return nil }
                key = name
            }
        }
        guard let key else { return nil }
        self.init(modifiers: modifiers, key: key)
    }

    /// Parses a chord such as "cmd+k cmd+s".
    public static func chord(_ string: String) -> [KeyStroke]? {
        let parts = string.split(separator: " ")
        let strokes = parts.compactMap { KeyStroke(String($0)) }
        return strokes.isEmpty || strokes.count != parts.count ? nil : strokes
    }
}

public enum KeyNames {
    static let labels: [String: String] = [
        "return": "↩", "enter": "⌅", "tab": "⇥", "space": "Space", "delete": "⌫", "forwarddelete": "⌦",
        "escape": "esc", "left": "←", "right": "→", "up": "↑", "down": "↓",
        "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟", "help": "Help", "plus": "+",
    ]

    static let byKeyCode: [UInt16: String] = [
        36: "return", 76: "enter", 48: "tab", 49: "space", 51: "delete", 117: "forwarddelete", 53: "escape",
        123: "left", 124: "right", 126: "up", 125: "down",
        115: "home", 119: "end", 116: "pageup", 121: "pagedown", 114: "help",
        122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6", 98: "f7", 100: "f8", 101: "f9",
        109: "f10", 103: "f11", 111: "f12", 105: "f13", 107: "f14", 113: "f15", 106: "f16", 64: "f17",
        79: "f18", 80: "f19", 90: "f20",
    ]

    public static func label(for key: String) -> String {
        // "ß".uppercased() is "SS", which is not what the keycap says.
        labels[key] ?? (key == "ß" ? key : key.uppercased())
    }

    static func canonical(_ name: String) -> String? {
        let aliases = ["esc": "escape", "backspace": "delete", "del": "forwarddelete", "+": "plus"]
        let name = aliases[name] ?? name
        return name.count == 1 || labels[name] != nil || byKeyCode.values.contains(name) ? name : nil
    }
}
