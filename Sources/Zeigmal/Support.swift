import AppKit
import SwiftUI
import ZeigmalCore

enum Resources {
    /// Contents/Resources in the app, the repository folder when started with `swift run`.
    static let folder: URL = {
        if let url = Bundle.main.resourceURL, FileManager.default.fileExists(atPath: url.appending(path: "Keymaps").path) {
            return url
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Resources")
    }()

    static let userKeymaps = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/Zeigmal/Keymaps")

    static func registerFonts() {
        let fonts = folder.appending(path: "Fonts")
        for file in (try? FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil)) ?? [] {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }
}

extension NSColor {
    convenience init(hex: String) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(
            srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    var hex: String {
        guard let c = usingColorSpace(.sRGB) else { return "#000000" }
        let parts = [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}

extension Color {
    static let ink = Color(nsColor: NSColor(hex: "#0A0A0A"))
    static let paper = Color(nsColor: NSColor(hex: "#FAFAFA"))
    static let label = Color(nsColor: NSColor(hex: "#666666"))
    static let amber = Color(nsColor: NSColor(hex: "#F5A524"))
}

extension Font {
    static func geist(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Geist", size: size).weight(weight) }
    static func geistMono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Geist Mono", size: size).weight(weight)
    }
}

extension Modifiers {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskShift) { insert(.shift) }
        if flags.contains(.maskCommand) { insert(.command) }
    }

    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }
}

extension AppRef {
    init?(_ app: NSRunningApplication?) {
        guard let app, let id = app.bundleIdentifier else { return nil }
        self.init(bundleID: id, name: app.localizedName ?? id)
    }
}

/// Transparent, click-through window above everything, on every Space and over full-screen apps.
final class OverlayWindow: NSPanel {
    init(frame: NSRect, content: NSView) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        contentView = content
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
