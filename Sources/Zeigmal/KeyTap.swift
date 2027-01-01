import AppKit
import ZeigmalCore

/// Listens to key presses. Listen-only: it can neither change nor block them.
/// macOS withholds events from every tap while a password field has secure input on.
@MainActor
final class KeyTap {
    struct Event: Sendable {
        var keyCode: UInt16
        var flags: CGEventFlags
        var targetPID: pid_t
    }

    var onKey: ((Event) -> Void)?
    var onModifiers: ((Event) -> Void)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        stop()
        let callback: CGEventTapCallBack = { _, type, event, context in
            let keyTap = Unmanaged<KeyTap>.fromOpaque(context!).takeUnretainedValue()
            let value = Event(
                keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)), flags: event.flags,
                targetPID: pid_t(event.getIntegerValueField(.eventTargetUnixProcessID)))
            MainActor.assumeIsolated { keyTap.receive(type, value) }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.flagsChanged.rawValue),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
    }

    private func receive(_ type: CGEventType, _ event: Event) {
        switch type {
        case .keyDown: onKey?(event)
        case .flagsChanged: onModifiers?(event)
        // macOS switches a tap off when it was slow once. Turn it back on.
        case .tapDisabledByTimeout, .tapDisabledByUserInput: if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default: break
        }
    }
}
