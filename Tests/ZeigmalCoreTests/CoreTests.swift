import Foundation
import Testing
@testable import ZeigmalCore

private let code = AppRef(bundleID: "com.microsoft.VSCode", name: "Code")
private let notes = AppRef(bundleID: "com.apple.Notes", name: "Notes")
private let start = Date(timeIntervalSince1970: 0)
private let keymapFolder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/Keymaps")

private func key(_ key: String, _ modifiers: Modifiers = []) -> Press {
    Press(modifiers: modifiers, key: key, text: modifiers.isEmpty && key.count == 1 ? key : "")
}

private func stream(_ mode: DisplayMode = .all) -> KeyStream {
    let stream = KeyStream()
    stream.mode = mode
    stream.keymaps = KeymapIndex(folders: [keymapFolder])
    return stream
}

@Suite struct StreamTests {
    @Test func typingRunsTogetherUntilAPause() {
        let s = stream()
        for (i, c) in ["h", "i"].enumerated() { s.press(key(c), app: notes, at: start + Double(i) * 0.5) }
        #expect(s.entries.map(\.parts) == [[.text("hi")]])
        s.press(key("x"), app: notes, at: start + 5)
        #expect(s.entries.map(\.parts) == [[.text("hi")], [.text("x")]])
    }

    @Test func typingInAnotherAppStartsANewLine() {
        let s = stream()
        s.press(key("a"), app: notes, at: start)
        s.press(key("b"), app: code, at: start + 0.1)
        #expect(s.entries.count == 2)
    }

    @Test func repeatedKeysAreCounted() {
        let s = stream()
        for i in 0..<3 { s.press(key("down"), app: notes, at: start + Double(i) * 0.1) }
        #expect(s.entries.map(\.parts) == [[.caps(["↓"], count: 3)]])
    }

    @Test func repeatedShortcutsAreCountedAndKeepTheirName() {
        let s = stream()
        for i in 0..<3 { s.press(key("z", .command), app: notes, at: start + Double(i)) }
        #expect(s.entries.map(\.parts) == [[.caps(["⌘", "Z"], count: 3)]])
        #expect(s.entries[0].name == "Undo")
    }

    @Test func chordShowsAtOnceAndIsNamedWhenComplete() {
        let s = stream()
        s.press(key("k", .command), app: code, at: start)
        #expect(s.entries.map(\.parts) == [[.caps(["⌘", "K"], count: 1)]])
        #expect(s.entries[0].name == nil)
        s.press(key("s", .command), app: code, at: start + 1)
        #expect(s.entries.map(\.parts) == [[.caps(["⌘", "K"], count: 1), .caps(["⌘", "S"], count: 1)]])
        #expect(s.entries[0].name == "Keyboard Shortcuts")
    }

    @Test func chordWithPlainSecondKey() {
        let s = stream(.shortcuts)
        s.press(key("k", .command), app: code, at: start)
        s.press(key("z"), app: code, at: start + 1)
        #expect(s.entries.map(\.name) == ["Zen Mode"])
    }

    @Test func brokenChordFallsApart() {
        let s = stream()
        s.press(key("k", .command), app: code, at: start)
        s.press(key("p", .command), app: code, at: start + 1)
        #expect(s.entries.map(\.name) == [nil, "Quick Open"])
    }

    @Test func appKeymapBeatsTheGeneralOne() {
        let s = stream()
        s.press(key("p", .command), app: notes, at: start)
        s.press(key("p", .command), app: code, at: start)
        #expect(s.entries.map(\.name) == ["Print", "Quick Open"])
    }

    @Test func shortcutModesNeverShowTyping() {
        for mode in [DisplayMode.shortcuts, .command, .named] {
            let s = stream(mode)
            s.press(key("s"), app: notes, at: start)
            s.press(Press(modifiers: .shift, key: "s", text: "S"), app: notes, at: start)
            s.press(Press(modifiers: .option, key: "l", text: "@"), app: notes, at: start)
            s.press(key("return"), app: notes, at: start)
            #expect(s.entries.isEmpty)
        }
    }

    @Test func modesFilterShortcuts() {
        func shown(_ mode: DisplayMode) -> [String?] {
            let s = stream(mode)
            s.press(key("left", .option), app: notes, at: start)
            s.press(key("j", .command), app: notes, at: start)
            s.press(key("c", .command), app: notes, at: start)
            return s.entries.map { if case let .caps(caps, _) = $0.parts[0] { caps.joined() } else { nil } }
        }
        #expect(shown(.shortcuts) == ["⌥←", "⌘J", "⌘C"])
        #expect(shown(.command) == ["⌘J", "⌘C"])
        #expect(shown(.named) == ["⌘C"])
    }

    @Test func namedModeShowsAChordOnlyOnceComplete() {
        let s = stream(.named)
        s.press(key("k", .command), app: code, at: start)
        #expect(s.entries.isEmpty)
        s.press(key("s", .command), app: code, at: start + 1)
        #expect(s.entries.map(\.name) == ["Keyboard Shortcuts"])
    }

    @Test func clicksWithModifiers() {
        let s = stream()
        s.click("Click", modifiers: [], app: notes, at: start)
        #expect(s.entries.isEmpty)
        s.click("Click", modifiers: .command, app: notes, at: start)
        s.click("Click", modifiers: .command, app: notes, at: start)
        #expect(s.entries.map(\.parts) == [[.caps(["⌘", "Click"], count: 2)]])
    }

    @Test func linesExpireAndAreLimited() {
        let s = stream()
        s.maxEntries = 2
        for (i, k) in ["1", "2", "3"].enumerated() { s.press(key(k, .command), app: notes, at: start + Double(i)) }
        #expect(s.entries.count == 2)
        s.expire(before: start + 1)
        #expect(s.entries.count == 1)
    }

    @Test func longTypingKeepsItsEnd() {
        let s = stream()
        for i in 0..<100 { s.press(key(i == 99 ? "z" : "a"), app: notes, at: start + Double(i) * 0.1) }
        guard case let .text(text)? = s.entries.last?.parts.last else { Issue.record("no text"); return }
        #expect(text.count == KeyStream.maxLength && text.hasSuffix("z"))
    }
}

@Suite struct KeymapTests {
    @Test func bundledKeymapsAreReadable() {
        #expect(KeymapIndex(folders: [keymapFolder]).problems == [])
    }

    @Test func parsesStrokes() {
        #expect(KeyStroke("cmd+shift+p") == KeyStroke(modifiers: [.command, .shift], key: "p"))
        #expect(KeyStroke("cmd+plus") == KeyStroke(modifiers: .command, key: "plus"))
        #expect(KeyStroke("alt+esc") == KeyStroke(modifiers: .option, key: "escape"))
        #expect(KeyStroke("cmd+nonsense") == nil)
        #expect(KeyStroke("cmd") == nil)
        #expect(KeyStroke.chord("cmd+k cmd+s")?.count == 2)
    }

    @Test func reportsWhatItCannotRead() {
        var index = KeymapIndex()
        index.add(Keymap(apps: ["*"], shortcuts: ["cmd+banana": "?"]), source: "mine.json")
        #expect(index.problems.count == 1)
    }
}

@MainActor @Suite struct LayoutTests {
    private func press(_ code: UInt16, _ modifiers: Modifiers = [], _ layout: String) throws -> Press? {
        let data = try #require(KeyTranslator.layout(id: "com.apple.keylayout.\(layout)"))
        return KeyTranslator().press(keyCode: code, modifiers: modifiers, layout: data)
    }

    @Test func germanLayoutSwapsYAndZ() throws {
        #expect(try press(16, .command, "German")?.caps == ["⌘", "Z"])
        #expect(try press(16, .command, "US")?.caps == ["⌘", "Y"])
    }

    @Test func optionLTypesAtSignOnGerman() throws {
        let at = try #require(try press(37, .option, "German"))
        #expect(at.text == "@" && at.isTyping && !at.isModified)
    }

    @Test func deadKeyWaitsForItsLetter() throws {
        let german = try #require(KeyTranslator.layout(id: "com.apple.keylayout.German"))
        let translator = KeyTranslator()
        #expect(translator.press(keyCode: 24, modifiers: [], layout: german) == nil)
        #expect(translator.press(keyCode: 14, modifiers: [], layout: german)?.text == "é")
        #expect(translator.press(keyCode: 14, modifiers: [], layout: german)?.text == "e")
    }

    @Test func slashOnGermanFindsTheCommentShortcut() throws {
        let slash = try #require(try press(26, [.command, .shift], "German"))
        #expect(slash.caps == ["⇧", "⌘", "7"])
        let s = stream()
        s.press(slash, app: code, at: start)
        #expect(s.entries.map(\.name) == ["Toggle Line Comment"])
    }

    @Test func plusZoomsInOnBothLayouts() throws {
        for (layout, code, modifiers) in [("German", 30, Modifiers.command), ("US", 24, [.command, .shift])] {
            let s = stream()
            s.press(try #require(try press(UInt16(code), modifiers, layout)), app: notes, at: start)
            #expect(s.entries.map(\.name) == ["Zoom In"], "\(layout)")
        }
    }

    @Test func spaceTypesAndControlSpaceDoesNot() throws {
        #expect(try press(49, [], "German")?.text == " ")
        #expect(try press(49, .control, "German")?.caps == ["⌃", "Space"])
    }
}

@Suite struct PreferencesTests {
    @Test func survivesARoundTrip() throws {
        var p = Preferences()
        p.haloSize = 99
        p.mode = .named
        p.keysHotKey = .none
        #expect(Preferences(stored: try JSONEncoder().encode(p)) == p)
    }

    @Test func badFieldsDoNotLoseTheRest() {
        let p = Preferences(stored: Data(#"{"haloSize": 99, "mode": "gone", "unknown": 1}"#.utf8))
        #expect(p.haloSize == 99 && p.mode == .shortcuts)
        #expect(Preferences(stored: Data("garbage".utf8)) == Preferences())
    }

    @Test func appFilter() {
        var p = Preferences()
        #expect(p.allows(app: "com.apple.Notes") && !p.allows(app: "com.1password.1password"))
        p.filter = .only
        p.filteredApps = ["com.apple.Notes"]
        #expect(p.allows(app: "com.apple.Notes") && !p.allows(app: "com.apple.Safari") && !p.allows(app: nil))
    }
}
