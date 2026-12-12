import Carbon
import ZeigmalCore

/// System-wide shortcuts. Carbon hot keys need no permission.
@MainActor
final class HotKeys {
    private var actions: [UInt32: () -> Void] = [:]
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    init() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id)
            let number = id.id
            let hotKeys = Unmanaged<HotKeys>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { hotKeys.actions[number]?() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func removeAll() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        actions = [:]
    }

    /// Returns false if another app owns the shortcut.
    func add(_ hotKey: HotKey, action: @escaping () -> Void) -> Bool {
        guard hotKey != .none else { return true }
        var modifiers = 0
        if hotKey.modifiers.contains(.command) { modifiers |= cmdKey }
        if hotKey.modifiers.contains(.shift) { modifiers |= shiftKey }
        if hotKey.modifiers.contains(.option) { modifiers |= optionKey }
        if hotKey.modifiers.contains(.control) { modifiers |= controlKey }
        let number = UInt32(references.count + 1)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(hotKey.keyCode), UInt32(modifiers), EventHotKeyID(signature: OSType(0x5A45_4947), id: number),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        references.append(reference)
        actions[number] = action
        return true
    }
}
