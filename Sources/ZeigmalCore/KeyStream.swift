import Foundation

public struct AppRef: Hashable, Sendable {
    public var bundleID: String
    public var name: String
    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

/// One line on screen.
public struct KeyEntry: Identifiable, Equatable, Sendable {
    public enum Part: Equatable, Sendable {
        case text(String)
        case caps([String], count: Int)
    }

    public let id: Int
    public var app: AppRef?
    public var parts: [Part]
    public var name: String?
    public var updated: Date
    public var isClick = false
}

public enum DisplayMode: String, Codable, CaseIterable, Sendable {
    case all, shortcuts, command, named
}

/// Groups key presses into lines: typing runs together, repeats are counted, chords are completed and named.
public final class KeyStream {
    public var mode: DisplayMode = .all
    public var maxEntries = 4
    public var keymaps = KeymapIndex()
    public private(set) var entries: [KeyEntry] = []
    /// The line for modifiers that are down while no key has been pressed with them yet.
    public private(set) var held: KeyEntry?
    public var visible: [KeyEntry] { Array((entries + (held.map { [$0] } ?? [])).suffix(maxEntries)) }

    static let typingPause: TimeInterval = 1
    static let chordPause: TimeInterval = 3
    static let maxLength = 36

    private enum Kind: Equatable { case typing, shortcut([Press]), click([String]) }
    private var lastKind: (id: Int, kind: Kind)?
    private var chord: (presses: [Press], entry: KeyEntry)?
    private var nextID = 0
    private var holding: Modifiers = []
    private var holdIsUsed = false
    /// A shortcut takes over the line of the modifiers it began with, so the line changes instead of jumping.
    private var heldID: Int?

    public init() {}

    public func press(_ press: Press, app: AppRef?, at now: Date = Date()) {
        useHold()
        defer { heldID = nil }
        if continueChord(press, app: app, at: now) { return }
        chord = nil

        // ⌥ may type a character and still be a shortcut in this app, so the keymap decides first.
        let mayHaveName = !press.modifiers.subtracting(.shift).isEmpty || press.key.isFunctionKey
        let match = mayHaveName ? keymaps.match([press], app: app?.bundleID) : .init()
        let isShortcut = press.isModified || match.name != nil || match.isPrefix

        if !isShortcut {
            guard mode == .all else { return }
            let part: KeyEntry.Part = press.isTyping ? .text(press.text) : .caps(press.caps, count: 1)
            append(part, app: app, at: now)
            return
        }

        if lastKind?.kind == .shortcut([press]), countUp(app: app, at: now) {
            if match.isPrefix, let entry = entries.last { chord = ([press], entry) }
            return
        }
        let entry = newEntry([.caps(press.caps, count: 1)], name: match.name, app: app, at: now)
        if isVisible(press, name: match.name) { show(entry, kind: .shortcut([press])) }
        if match.isPrefix { chord = ([press], entry) }
    }

    /// The modifiers that are down now. ⇧ alone is not shown, and neither is what is left after a shortcut.
    public func hold(_ modifiers: Modifiers, app: AppRef?, at now: Date = Date()) {
        holding = modifiers.subtracting(.shift)
        if holding.isEmpty { holdIsUsed = false }
        let isShown = switch mode {
        // ⌥ types characters here.
        case .all: !holding.subtracting(.option).isEmpty
        case .shortcuts: !holding.isEmpty
        case .command: holding.contains(.command)
        case .named: false
        }
        guard isShown, !holdIsUsed else {
            held = nil
            return
        }
        let parts = [KeyEntry.Part.caps(modifiers.glyphs, count: 1)]
        if held?.app == app, held != nil {
            held?.parts = parts
            held?.updated = now
        } else {
            held = newEntry(parts, name: nil, app: app, at: now)
        }
    }

    /// Ignores the modifiers that are down until they are released.
    public func skipHold(_ modifiers: Modifiers) {
        holding = modifiers.subtracting(.shift)
        useHold()
        heldID = nil
    }

    private func useHold() {
        heldID = held?.id
        held = nil
        holdIsUsed = !holding.isEmpty
    }

    /// A click, with the modifiers held. Without any, the display mode does not matter.
    public func click(_ label: String, modifiers: Modifiers, app: AppRef?, at now: Date = Date()) {
        guard modifiers.isEmpty || (mode != .named && (mode != .command || modifiers.contains(.command))) else { return }
        useHold()
        defer { heldID = nil }
        chord = nil
        let caps = modifiers.glyphs + [label]
        if lastKind?.kind == .click(caps), countUp(app: app, at: now) { return }
        var entry = newEntry([.caps(caps, count: 1)], name: nil, app: app, at: now)
        entry.isClick = true
        show(entry, kind: .click(caps))
    }

    public func expire(before date: Date) {
        entries.removeAll { $0.updated <= date }
    }

    public func clear() {
        entries = []
        chord = nil
        lastKind = nil
        held = nil
    }

    // MARK: -

    private func isVisible(_ press: Press, name: String?) -> Bool {
        switch mode {
        case .all: true
        case .shortcuts: true
        case .command: press.modifiers.contains(.command)
        case .named: name != nil
        }
    }

    private func continueChord(_ press: Press, app: AppRef?, at now: Date) -> Bool {
        guard var (presses, entry) = chord, entry.app == app,
              now.timeIntervalSince(entry.updated) <= Self.chordPause else { return false }
        presses.append(press)
        let match = keymaps.match(presses, app: app?.bundleID)
        guard match.name != nil || match.isPrefix else { return false }

        entry.parts.append(.caps(press.caps, count: 1))
        entry.name = match.name
        entry.updated = now
        chord = match.isPrefix ? (presses, entry) : nil
        if isVisible(presses[0], name: match.name) { show(entry, kind: .shortcut(presses)) }
        return true
    }

    private func append(_ part: KeyEntry.Part, app: AppRef?, at now: Date) {
        guard let last = entries.indices.last, let lastKind, lastKind.kind == .typing, lastKind.id == entries[last].id,
              entries[last].app == app, now.timeIntervalSince(entries[last].updated) <= Self.typingPause else {
            show(newEntry([part], name: nil, app: app, at: now), kind: .typing)
            return
        }
        switch (entries[last].parts.last, part) {
        case let (.text(old), .text(new)):
            entries[last].parts[entries[last].parts.count - 1] = .text(old + new)
        case let (.caps(old, count), .caps(new, _)) where old == new:
            entries[last].parts[entries[last].parts.count - 1] = .caps(old, count: count + 1)
        default:
            entries[last].parts.append(part)
        }
        entries[last].parts = Self.trimmed(entries[last].parts)
        entries[last].updated = now
    }

    private func countUp(app: AppRef?, at now: Date) -> Bool {
        guard let last = entries.indices.last, lastKind?.id == entries[last].id, entries[last].app == app,
              case let .caps(caps, count)? = entries[last].parts.last else { return false }
        entries[last].parts[entries[last].parts.count - 1] = .caps(caps, count: count + 1)
        entries[last].updated = now
        return true
    }

    private func newEntry(_ parts: [KeyEntry.Part], name: String?, app: AppRef?, at now: Date) -> KeyEntry {
        if let id = heldID {
            heldID = nil
            return KeyEntry(id: id, app: app, parts: parts, name: name, updated: now)
        }
        nextID += 1
        return KeyEntry(id: nextID, app: app, parts: parts, name: name, updated: now)
    }

    private func show(_ entry: KeyEntry, kind: Kind) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        } else {
            entries.append(entry)
            entries.removeFirst(max(0, entries.count - maxEntries))
        }
        lastKind = (entry.id, kind)
    }

    /// Keeps the end of a long line, so continuous typing scrolls instead of growing.
    private static func trimmed(_ parts: [KeyEntry.Part]) -> [KeyEntry.Part] {
        var room = maxLength
        var result: [KeyEntry.Part] = []
        for part in parts.reversed() where room > 0 {
            switch part {
            case let .text(text):
                result.append(.text(String(text.suffix(room))))
                room -= text.count
            case .caps:
                result.append(part)
                room -= 3
            }
        }
        return result.reversed()
    }
}

private extension String {
    var isFunctionKey: Bool { count > 1 && first == "f" && dropFirst().allSatisfy(\.isNumber) }
}
