import Foundation

public enum Placement: String, Codable, CaseIterable, Sendable {
    case topLeft, topCenter, topRight, bottomLeft, bottomCenter, bottomRight
    public var isTop: Bool { [.topLeft, .topCenter, .topRight].contains(self) }
}

/// The outline of a line. A pill also marks clicks with a coloured border.
public enum LineShape: String, Codable, CaseIterable, Sendable { case box, pill }
public enum DisplayChoice: String, Codable, CaseIterable, Sendable { case pointer, main }
public enum AppFilter: String, Codable, CaseIterable, Sendable { case except, only }

public struct HotKey: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: Modifiers
    /// No shortcut set.
    public static let none = HotKey(keyCode: 0, modifiers: [])
    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    // Pointer
    public var haloEnabled = true
    public var haloSize = 72.0
    public var haloOpacity = 0.35
    public var haloColor = "#F5A524"
    public var clicksEnabled = true
    public var clickSize = 48.0
    public var clickOpacity = 0.9
    public var clickDuration = 0.5
    public var clickColor = "#F5A524"

    // Keys
    public var keysEnabled = true
    public var mode = DisplayMode.shortcuts
    public var modifierClicks = true
    public var plainClicks = true
    public var heldModifiers = true
    public var showNames = true
    public var showAppIcon = true
    public var showSpaces = false
    public var anchor = Placement.bottomCenter
    public var display = DisplayChoice.pointer
    public var marginX = 40.0
    public var marginY = 40.0
    public var fontSize = 28.0
    public var shape = LineShape.box
    public var clickBorderColor = "#D6FF4A"
    public var textColor = "#EDEDED"
    public var backgroundColor = "#0A0A0A"
    public var backgroundOpacity = 0.92
    public var fadeDelay = 2.5
    public var maxEntries = 4

    // Apps. Password managers stay off screen unless the user decides otherwise.
    public var filter = AppFilter.except
    public var filteredApps = [
        "com.1password.1password", "com.apple.Passwords", "com.apple.keychainaccess",
        "com.bitwarden.desktop", "org.keepassxc.keepassxc",
    ]

    // ⌃⌥⌘K and ⌃⌥⌘P
    public var keysHotKey = HotKey(keyCode: 40, modifiers: [.control, .option, .command])
    public var pointerHotKey = HotKey(keyCode: 35, modifiers: [.control, .option, .command])

    public init() {}

    public func allows(app bundleID: String?) -> Bool {
        let isListed = bundleID.map(filteredApps.contains) ?? false
        return filter == .except ? !isListed : isListed
    }

    /// Reads stored settings on top of the defaults, so fields added later or unreadable ones do not lose the rest.
    public init(stored data: Data) {
        self.init()
        guard let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        for (key, value) in stored {
            guard var object = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any]
            else { return }
            object[key] = value
            if let merged = try? JSONSerialization.data(withJSONObject: object),
               let next = try? JSONDecoder().decode(Preferences.self, from: merged) { self = next }
        }
    }
}
