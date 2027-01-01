import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZeigmalCore

struct SettingsActions {
    var playSample: @MainActor () -> Void = {}
    var openKeymaps: @MainActor () -> Void = {}
    var reloadKeymaps: @MainActor () -> Void = {}
    var record: @MainActor (WritableKeyPath<Preferences, HotKey>) -> Void = { _ in }
}

struct SettingsView: View {
    @Bindable var settings: Settings
    var actions = SettingsActions()

    var body: some View {
        TabView(selection: $settings.tab) {
            page { pointer }.tabItem { Text("Pointer") }.tag(SettingsTab.pointer)
            page { keystrokes }.tabItem { Text("Keystrokes") }.tag(SettingsTab.keystrokes)
            page { look }.tabItem { Text("Look") }.tag(SettingsTab.look)
            page { apps }.tabItem { Text("Apps & Names") }.tag(SettingsTab.apps)
        }
        .padding(16)
        .frame(width: 540, height: 600)
        .background(Color.paper)
        .font(.geist(13))
        .foregroundStyle(Color.ink)
        .tint(.amber)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        Form { content() }.formStyle(.grouped).scrollContentBackground(.hidden)
    }

    // MARK: Pages

    @ViewBuilder private var pointer: some View {
        Section("Pointer") {
            Toggle("Highlight the pointer", isOn: $settings.prefs.haloEnabled)
            Group {
                slider("Size", $settings.prefs.haloSize, 24...200, "pt")
                slider("Opacity", $settings.prefs.haloOpacity, 0.05...1, "%")
                color("Color", $settings.prefs.haloColor)
            }.disabled(!settings.prefs.haloEnabled)
            hotKey("Turn on or off", \.pointerHotKey)
        }
        Section {
            Toggle("Highlight clicks", isOn: $settings.prefs.clicksEnabled)
            Group {
                slider("Size", $settings.prefs.clickSize, 16...200, "pt")
                slider("Opacity", $settings.prefs.clickOpacity, 0.1...1, "%")
                slider("Fades after", $settings.prefs.clickDuration, 0.1...2, "s")
                color("Color", $settings.prefs.clickColor)
            }.disabled(!settings.prefs.clicksEnabled)
        } header: {
            Text("Clicks")
        } footer: {
            note("One ring is a left click, two rings are a right click.")
        }
    }

    @ViewBuilder private var keystrokes: some View {
        if !settings.hasKeyAccess { access }
        Section("Keystrokes") {
            Toggle("Show keystrokes", isOn: $settings.prefs.keysEnabled)
            Picker("Show", selection: $settings.prefs.mode) {
                ForEach(DisplayMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            hotKey("Turn on or off", \.keysHotKey)
        }
        Section("Details") {
            Toggle("⌃, ⌥ and ⌘ as soon as they are held", isOn: $settings.prefs.heldModifiers)
            Toggle("Clicks", isOn: $settings.prefs.plainClicks)
            Toggle("Clicks with a modifier, such as ⌘ Click", isOn: $settings.prefs.modifierClicks)
            Toggle("Spaces as ␣ while typing", isOn: $settings.prefs.showSpaces)
        }
        Section {
            Text("Password fields stay hidden, because macOS blocks them for every app. Some terminal password prompts are not protected. Turn keystrokes off before you type there.")
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            Text("Passwords")
        } footer: {
            note("Nothing is stored or sent. Keystrokes are only in memory until they fade.")
        }
    }

    private var access: some View {
        Section("Permission needed") {
            Text("macOS lets apps see keystrokes only with your permission. Turn on Zeigmal under Privacy & Security, Input Monitoring. The pointer highlight works without it.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Input Monitoring") {
                    // Puts Zeigmal in the list, then shows the list.
                    CGRequestListenEventAccess()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Button("Restart Zeigmal") { Self.relaunch() }
            }
        }
    }

    @ViewBuilder private var look: some View {
        Section("Position") {
            Picker("Place", selection: $settings.prefs.anchor) {
                ForEach(Placement.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Display", selection: $settings.prefs.display) {
                Text("With the pointer").tag(DisplayChoice.pointer)
                Text("Main display").tag(DisplayChoice.main)
            }
            slider("Distance from the side", $settings.prefs.marginX, 0...Self.maxMargin(\.width), "pt")
            slider("Distance from top or bottom", $settings.prefs.marginY, 0...Self.maxMargin(\.height), "pt")
        }
        Section("Style") {
            Picker("Shape", selection: $settings.prefs.shape) {
                Text("Box").tag(LineShape.box)
                Text("Pill").tag(LineShape.pill)
            }
            if settings.prefs.shape == .pill { color("Border for clicks", $settings.prefs.clickBorderColor) }
            slider("Text size", $settings.prefs.fontSize, 14...72, "pt")
            color("Text", $settings.prefs.textColor)
            color("Background", $settings.prefs.backgroundColor)
            slider("Background opacity", $settings.prefs.backgroundOpacity, 0...1, "%")
            slider("Stays for", $settings.prefs.fadeDelay, 0.5...10, "s")
            Stepper("Lines at once: \(settings.prefs.maxEntries)", value: $settings.prefs.maxEntries, in: 1...10)
            Toggle("App icon", isOn: $settings.prefs.showAppIcon)
            Toggle("Shortcut names", isOn: $settings.prefs.showNames)
        }
        Section { Button("Play a Sample", action: actions.playSample) }
    }

    @ViewBuilder private var apps: some View {
        Section("Show keystrokes") {
            Picker("Where", selection: $settings.prefs.filter) {
                Text("In every app except these").tag(AppFilter.except)
                Text("Only in these apps").tag(AppFilter.only)
            }
            ForEach(settings.prefs.filteredApps, id: \.self) { id in
                HStack {
                    if let icon = AppIcons.icon(for: id) { Image(nsImage: icon).resizable().frame(width: 18, height: 18) }
                    Text(Self.appName(id))
                    Spacer()
                    Button("Remove") { settings.prefs.filteredApps.removeAll { $0 == id } }
                        .accessibilityLabel("Remove \(Self.appName(id))")
                }
            }
            Button("Add App…", action: addApp)
        }
        Section {
            HStack {
                Button("Open Keymap Folder", action: actions.openKeymaps)
                Button("Reload", action: actions.reloadKeymaps)
            }
            ForEach(settings.keymapProblems, id: \.self) { Label($0, systemImage: "exclamationmark.triangle") }
        } header: {
            Text("Shortcut names")
        } footer: {
            note("Zeigmal knows names for macOS, Finder, browsers, terminals, VS Code and Obsidian. Add your own as JSON files; they win over the built-in ones.")
        }
    }

    // MARK: Rows

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Color.label).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(
        _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ unit: String
    ) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range).labelsHidden().accessibilityLabel(title)
                Text(Self.format(value.wrappedValue, unit)).font(.geistMono(12)).foregroundStyle(Color.label)
                    .frame(width: 52, alignment: .trailing)
            }.frame(width: 250)
        }
    }

    private static func format(_ value: Double, _ unit: String) -> String {
        switch unit {
        case "%": "\(Int((value * 100).rounded())) %"
        case "s": String(format: "%.1f s", value)
        default: "\(Int(value.rounded())) \(unit)"
        }
    }

    private func color(_ title: String, _ hex: Binding<String>) -> some View {
        ColorPicker(title, selection: Binding(
            get: { Color(nsColor: NSColor(hex: hex.wrappedValue)) },
            set: { hex.wrappedValue = NSColor($0).hex }), supportsOpacity: false)
    }

    private func hotKey(_ title: String, _ path: WritableKeyPath<Preferences, HotKey>) -> some View {
        LabeledContent(title) {
            VStack(alignment: .trailing, spacing: 4) {
                Button {
                    actions.record(path)
                } label: {
                    let label = settings.prefs[keyPath: path].label
                    Text(settings.recording == path ? "Press keys, ⌫ clears, esc cancels" : label.isEmpty ? "Set Shortcut" : label)
                }
                if settings.failedHotKeys.contains(path) {
                    Text("Another app uses this shortcut. Choose a different one.").font(.geist(12))
                }
            }
        }
    }

    // MARK: Helpers

    /// Dragging can put the lines anywhere up to the middle of a display.
    private static func maxMargin(_ side: KeyPath<NSSize, CGFloat>) -> Double {
        max(600, NSScreen.screens.map { $0.frame.size[keyPath: side] / 2 }.max() ?? 0)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier })
        where !settings.prefs.filteredApps.contains(id) {
            settings.prefs.filteredApps.append(id)
        }
    }

    private static func appName(_ bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            ?? "\(bundleID) (not installed)"
    }

    private static func relaunch() {
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

extension Placement {
    var title: String {
        switch self {
        case .topLeft: "Top left"
        case .topCenter: "Top center"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottomCenter: "Bottom center"
        case .bottomRight: "Bottom right"
        }
    }
}
