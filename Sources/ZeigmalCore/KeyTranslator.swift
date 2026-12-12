import Carbon
import Foundation

/// Turns key codes into `Press` values using a keyboard layout, including dead keys (´ then e gives é).
public final class KeyTranslator {
    private var deadKeyState: UInt32 = 0

    public init() {}

    /// The layout data of the keyboard in use. Call on the main thread.
    public static func currentLayout() -> Data? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return nil }
        return layoutData(of: source)
    }

    static func layout(id: String) -> Data? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
              let source = list.first else { return nil }
        return layoutData(of: source)
    }

    private static func layoutData(of source: TISInputSource) -> Data? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    }

    /// Returns nil while a dead key waits for the next press.
    public func press(keyCode: UInt16, modifiers: Modifiers, capsLock: Bool = false, layout: Data) -> Press? {
        let isShortcut = modifiers.contains(.command) || modifiers.contains(.control)

        if let name = KeyNames.byKeyCode[keyCode] {
            // Space after a dead key types the accent itself.
            if name == "space", modifiers.subtracting(.shift).isEmpty {
                let typed = deadKeyState == 0 ? " " : translate(keyCode, 0, layout, &deadKeyState)
                return Press(modifiers: modifiers, key: name, text: typed.isEmpty ? " " : typed)
            }
            deadKeyState = 0
            return Press(modifiers: modifiers, key: name)
        }

        // Some layouts switch to Latin letters while ⌘ is down, so ask for that state.
        let base = plain(keyCode, modifiers.contains(.command) ? Self.command : 0, layout)
        let shifted = plain(keyCode, Self.shift, layout)
        guard !isShortcut else {
            deadKeyState = 0
            return Press(modifiers: modifiers, key: base.lowercased(), shiftedKey: shifted)
        }

        var state: UInt32 = 0
        if modifiers.contains(.shift) { state |= Self.shift }
        if modifiers.contains(.option) { state |= Self.option }
        if capsLock { state |= Self.capsLock }
        let text = translate(keyCode, state, layout, &deadKeyState)
        if text.isEmpty, deadKeyState != 0 { return nil }
        return Press(modifiers: modifiers, key: base.lowercased(), shiftedKey: shifted, text: text)
    }

    // Carbon modifier bits, shifted right by 8 as UCKeyTranslate expects.
    private static let command: UInt32 = 0x01, shift: UInt32 = 0x02, capsLock: UInt32 = 0x04, option: UInt32 = 0x08

    private func plain(_ keyCode: UInt16, _ state: UInt32, _ layout: Data) -> String {
        var none: UInt32 = 0
        return translate(keyCode, state, layout, &none, options: OptionBits(1 << kUCKeyTranslateNoDeadKeysBit))
    }

    private func translate(
        _ keyCode: UInt16, _ state: UInt32, _ layout: Data, _ dead: inout UInt32, options: OptionBits = 0
    ) -> String {
        var length = 0
        var characters = [UniChar](repeating: 0, count: 8)
        let status = layout.withUnsafeBytes { bytes -> OSStatus in
            guard let pointer = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(
                pointer, keyCode, UInt16(kUCKeyActionDown), state, UInt32(LMGetKbdType()), options,
                &dead, characters.count, &length, &characters)
        }
        guard status == noErr else { return "" }
        let text = String(utf16CodeUnits: characters, count: length)
        return text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } ? "" : text
    }
}
