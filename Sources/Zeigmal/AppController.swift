import AppKit
import Carbon
import ServiceManagement
import SwiftUI
import ZeigmalCore

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings()
    private let translator = KeyTranslator()
    private let stream = KeyStream()
    private let keyTap = KeyTap()
    private let pointer = PointerOverlay()
    private let keys = KeyOverlay()
    private var hotKeys: HotKeys?
    private var registered: [HotKey] = []
    private var monitors: [Any] = []
    private var expiry: Timer?
    private var accessCheck: Timer?
    private var statusItem: NSStatusItem?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Resources.registerFonts()
        loadKeymaps()
        hotKeys = HotKeys()
        settings.onChange = { [weak self] in self?.apply() }
        keyTap.onKey = { [weak self] in self?.handle($0) }
        keyTap.onModifiers = { [weak self] in self?.hold($0) }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        watchMouse()
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        checkAccess()
        apply()
        if !settings.hasKeyAccess {
            settings.tab = .keystrokes
            openSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    // MARK: Applying settings

    private func apply() {
        let prefs = settings.prefs
        stream.mode = prefs.mode
        stream.maxEntries = prefs.maxEntries
        pointer.update(prefs)
        keys.update(prefs)
        if prefs.keysEnabled {
            if settings.hasKeyAccess { keyTap.start() }
        } else {
            keyTap.stop()
            stream.clear()
        }
        refresh()
        registerHotKeys()
        let isOn = prefs.keysEnabled || prefs.haloEnabled || prefs.clicksEnabled
        statusItem?.button?.image = NSImage(
            systemSymbolName: isOn ? "cursorarrow.rays" : "cursorarrow", accessibilityDescription: "Zeigmal")
    }

    private func registerHotKeys() {
        guard let hotKeys else { return }
        // While recording, the old shortcuts must not fire.
        let wanted = settings.recording == nil ? [settings.prefs.keysHotKey, settings.prefs.pointerHotKey] : []
        guard wanted != registered else { return }
        registered = wanted
        hotKeys.removeAll()
        settings.failedHotKeys = []
        guard !wanted.isEmpty else { return }
        if !hotKeys.add(wanted[0], action: { [weak self] in self?.toggleKeys() }) {
            settings.failedHotKeys.insert(\.keysHotKey)
        }
        if !hotKeys.add(wanted[1], action: { [weak self] in self?.togglePointer() }) {
            settings.failedHotKeys.insert(\.pointerHotKey)
        }
    }

    private func loadKeymaps() {
        stream.keymaps = KeymapIndex(folders: [Resources.folder.appending(path: "Keymaps"), Resources.userKeymaps])
        settings.keymapProblems = stream.keymaps.problems
    }

    /// Input Monitoring can be granted while the app runs, so look again until it is.
    private func checkAccess() {
        settings.hasKeyAccess = CGPreflightListenEventAccess()
        accessCheck?.invalidate()
        guard !settings.hasKeyAccess else { return }
        accessCheck = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, CGPreflightListenEventAccess() else { return }
                self.checkAccess()
                self.apply()
            }
        }
    }

    // MARK: Keys

    private func handle(_ event: KeyTap.Event) {
        let prefs = settings.prefs
        guard prefs.keysEnabled, settings.recording == nil else { return }
        let modifiers = Modifiers(event.flags)
        let pressed = HotKey(keyCode: event.keyCode, modifiers: modifiers)
        guard pressed != prefs.keysHotKey, pressed != prefs.pointerHotKey else {
            stream.skipHold(modifiers)
            refresh()
            return
        }

        let (app, isAllowed) = receiver(of: event)
        guard isAllowed else { return }

        guard let layout = KeyTranslator.currentLayout(),
              let press = translator.press(
                keyCode: event.keyCode, modifiers: modifiers, capsLock: event.flags.contains(.maskAlphaShift), layout: layout)
        else { return }
        stream.press(press, app: app)
        refresh()
    }

    private func hold(_ event: KeyTap.Event) {
        let prefs = settings.prefs
        let (app, isAllowed) = receiver(of: event)
        let isShown = prefs.keysEnabled && prefs.heldModifiers && settings.recording == nil && isAllowed
        stream.hold(isShown ? Modifiers(event.flags) : [], app: app)
        refresh()
    }

    /// A launcher or password prompt can receive keys without being the frontmost app, so check both.
    private func receiver(of event: KeyTap.Event) -> (app: AppRef?, isAllowed: Bool) {
        let prefs = settings.prefs
        let front = AppRef(NSWorkspace.shared.frontmostApplication)
        let target = event.targetPID > 0 ? AppRef(NSRunningApplication(processIdentifier: event.targetPID)) : nil
        let app = target ?? front
        return (app, prefs.allows(app: app?.bundleID) && (prefs.filter == .only || prefs.allows(app: front?.bundleID)))
    }

    /// Shows what the stream holds and wakes up again when the oldest line is due.
    private func refresh() {
        stream.expire(before: Date() - settings.prefs.fadeDelay)
        // The release is not reported if a password field took over in the meantime, so look at the keys themselves.
        if stream.held != nil, Modifiers(CGEventSource.flagsState(.combinedSessionState)).isEmpty {
            stream.hold([], app: nil)
        }
        keys.show(stream.visible)
        expiry?.invalidate()
        var waits = stream.entries.map { max(0.02, $0.updated.timeIntervalSinceNow + settings.prefs.fadeDelay + 0.01) }
        if stream.held != nil { waits.append(0.5) }
        guard let wait = waits.min() else { return }
        let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }

    private func playSample() {
        let finder = AppRef(bundleID: "com.apple.finder", name: "Finder")
        var steps: [() -> Void] = []
        let stream = stream
        let add = { (press: Press) in steps.append { stream.press(press, app: finder) } }
        for _ in 0..<3 { add(Press(modifiers: .command, key: "z")) }
        add(Press(modifiers: [.command, .shift], key: "n"))
        for letter in "Zeig mal" { add(Press(key: letter.lowercased(), text: String(letter))) }
        add(Press(key: "return"))
        add(Press(modifiers: [.option, .command], key: "left"))
        for (index, step) in steps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.18) { [weak self] in
                step()
                self?.refresh()
            }
        }
    }

    // MARK: Mouse

    private func watchMouse() {
        let mask: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged,
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
        ]
        // The global monitor covers other apps, the local one our own windows. Neither needs a permission.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) { monitors.append(local) }
        if let recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.record(event) ?? false } ? nil : event
        }) { monitors.append(recorder) }
    }

    private func handle(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown: pointer.press(.left, at: point)
        case .rightMouseDown: pointer.press(.right, at: point)
        case .leftMouseUp: pointer.release(.left)
        case .rightMouseUp: pointer.release(.right)
        default: pointer.move(to: point)
        }
        guard event.type == .leftMouseDown || event.type == .rightMouseDown, !keys.isMoving else { return }
        let front = AppRef(NSWorkspace.shared.frontmostApplication)
        let modifiers = Modifiers(event.modifierFlags)
        guard settings.prefs.keysEnabled, settings.prefs.allows(app: front?.bundleID),
              modifiers.isEmpty ? settings.prefs.plainClicks : settings.prefs.modifierClicks else { return }
        stream.click(event.type == .leftMouseDown ? "Click" : "Right Click", modifiers: modifiers, app: front)
        refresh()
    }

    @objc private func displaysChanged() { pointer.rebuild() }

    // MARK: Recording a shortcut

    private func record(_ event: NSEvent) -> Bool {
        guard let path = settings.recording else { return false }
        let modifiers = Modifiers(event.modifierFlags)
        if event.keyCode == UInt16(kVK_Escape), modifiers.isEmpty {
            settings.recording = nil
        } else if event.keyCode == UInt16(kVK_Delete), modifiers.isEmpty {
            settings.recording = nil
            settings.prefs[keyPath: path] = .none
        } else if !modifiers.subtracting(.shift).isEmpty {
            settings.recording = nil
            settings.prefs[keyPath: path] = HotKey(keyCode: event.keyCode, modifiers: modifiers)
        } else {
            NSSound.beep()
        }
        registerHotKeys()
        return true
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let prefs = settings.prefs
        if !settings.hasKeyAccess {
            menu.addItem(item("Allow Keystrokes…", #selector(openSettings)))
            menu.addItem(.separator())
        } else if prefs.keysEnabled, IsSecureEventInputEnabled() {
            menu.addItem(withTitle: "Keystrokes paused: a password field is active", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        menu.addItem(item("Show Keystrokes", #selector(toggleKeys), on: prefs.keysEnabled, hotKey: prefs.keysHotKey))
        menu.addItem(item(
            "Highlight Pointer", #selector(togglePointer), on: prefs.haloEnabled, hotKey: prefs.pointerHotKey))
        menu.addItem(item("Highlight Clicks", #selector(toggleClicks), on: prefs.clicksEnabled))
        menu.addItem(.separator())
        for mode in DisplayMode.allCases {
            let entry = item(mode.title, #selector(chooseMode), on: prefs.mode == mode)
            entry.representedObject = mode.rawValue
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(item("Move Key Display", #selector(moveKeys)))
        menu.addItem(item("Start at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(item("Quit Zeigmal", #selector(quit), key: "q"))
    }

    private func item(
        _ title: String, _ action: Selector, on: Bool = false, hotKey: HotKey = .none, key: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = on ? .on : .off
        if hotKey != .none { item.badge = NSMenuItemBadge(string: hotKey.label) }
        return item
    }

    @objc private func toggleKeys() {
        settings.prefs.keysEnabled.toggle()
        // The modifiers of the global shortcut are still down.
        stream.skipHold(Modifiers(CGEventSource.flagsState(.combinedSessionState)))
        refresh()
    }

    @objc private func moveKeys() {
        let sample = KeyStream()
        sample.press(Press(key: "d", text: "Drag me"), app: AppRef(bundleID: "xyz.wiemers.zeigmal", name: "Zeigmal"))
        guard let line = sample.entries.first else { return }
        keys.move(line) { [weak self] in self?.settings.prefs.position = $0 }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch where service.status != .requiresApproval {
            NSApp.activate()
            NSAlert(error: error).runModal()
        } catch {}
        // Switched off in System Settings before: only the user can allow it again.
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
    @objc private func togglePointer() { settings.prefs.haloEnabled.toggle() }
    @objc private func toggleClicks() { settings.prefs.clicksEnabled.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func chooseMode(_ sender: NSMenuItem) {
        if let mode = (sender.representedObject as? String).flatMap(DisplayMode.init) { settings.prefs.mode = mode }
    }

    @objc private func openSettings() {
        if window == nil {
            let view = SettingsView(settings: settings, actions: SettingsActions(
                playSample: { [weak self] in self?.playSample() },
                openKeymaps: { [weak self] in self?.openKeymaps() },
                reloadKeymaps: { [weak self] in self?.loadKeymaps() },
                record: { [weak self] path in
                    self?.settings.recording = path
                    self?.registerHotKeys()
                }))
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Zeigmal"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.appearance = NSAppearance(named: .aqua)
            window.backgroundColor = NSColor(hex: "#FAFAFA")
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Opens the user's keymap folder, with an example to copy from on first use.
    private func openKeymaps() {
        let folder = Resources.userKeymaps
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let example = folder.appending(path: "example.json")
        if (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
            try? Data("""
            {
              "apps": ["com.example.app"],
              "shortcuts": {
                "shift+cmd+p": "Name to show",
                "cmd+k cmd+s": "Name of a two-step shortcut"
              }
            }

            """.utf8).write(to: example)
        }
        NSWorkspace.shared.open(folder)
    }
}

extension HotKey {
    @MainActor var label: String {
        guard self != .none, let layout = KeyTranslator.currentLayout(),
              let press = KeyTranslator().press(keyCode: keyCode, modifiers: modifiers.union(.command), layout: layout)
        else { return "" }
        return (modifiers.glyphs + press.caps.suffix(1)).joined()
    }
}

extension DisplayMode {
    var title: String {
        switch self {
        case .all: "Everything I Type"
        case .shortcuts: "Shortcuts with ⌃, ⌥ or ⌘"
        case .command: "⌘ Shortcuts Only"
        case .named: "Shortcuts with a Name Only"
        }
    }
}
