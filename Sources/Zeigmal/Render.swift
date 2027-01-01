import AppKit
import SwiftUI
import ZeigmalCore

@MainActor
enum Render {
    static func write(to folder: URL) {
        Resources.registerFonts()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        overlay().write(to: folder.appending(path: "overlay.png"))
        hero().write(to: folder.appending(path: "hero.png"))
        for page in SettingsTab.allCases.indices { settings(page: page).write(to: folder.appending(path: "settings-\(page + 1).png")) }
    }

    /// Left half on white, right half on black, because the overlay has to work on both.
    private static func overlay() -> NSBitmapImageRep {
        let size = NSSize(width: 1400, height: 760)
        let stream = KeyStream()
        stream.keymaps = KeymapIndex(folders: [Resources.folder.appending(path: "Keymaps")])
        stream.maxEntries = 6
        let finder = AppRef(bundleID: "com.apple.finder", name: "Finder")
        let code = AppRef(bundleID: "com.microsoft.VSCode", name: "Code")
        for _ in 0..<3 { stream.press(Press(modifiers: .command, key: "z"), app: finder) }
        stream.press(Press(modifiers: [.command, .shift], key: "n"), app: finder)
        for letter in "Grüße, Zeig mal" { stream.press(Press(key: "x", text: String(letter)), app: finder) }
        for _ in 0..<2 { stream.press(Press(key: "delete"), app: finder) }
        stream.press(Press(key: "return"), app: finder)
        stream.press(Press(modifiers: .command, key: "k"), app: code)
        stream.press(Press(modifiers: .command, key: "s"), app: code)
        stream.click("Click", modifiers: [.command, .option], app: finder)
        stream.click("Right Click", modifiers: [], app: finder)
        stream.press(Press(modifiers: [.control, .option, .shift, .command], key: "escape"), app: finder)
        stream.hold([.option, .command], app: finder)

        let root = NSView(frame: NSRect(origin: .zero, size: size))
        for (index, anchor) in [Placement.bottomLeft, .topRight].enumerated() {
            let frame = NSRect(x: CGFloat(index) * 700, y: 0, width: 700, height: size.height)
            let background = NSView(frame: frame)
            background.wantsLayer = true
            background.layer?.backgroundColor = index == 0 ? .white : .black
            root.addSubview(background)

            let model = KeyOverlayModel()
            model.prefs.anchor = anchor
            model.prefs.shape = index == 0 ? .box : .pill
            model.entries = stream.visible
            let host = NSHostingView(rootView: KeyOverlayView(model: model))
            host.frame = frame
            root.addSubview(host)

            let pointer = PointerView(frame: frame)
            root.addSubview(pointer)
            let y: CGFloat = index == 0 ? 660 : 100
            pointer.press(.left, at: NSPoint(x: 260, y: y))
            pointer.press(.right, at: NSPoint(x: 400, y: y))
            let cursor = NSImageView(image: NSCursor.arrow.image)
            cursor.frame = NSRect(x: frame.minX + 118, y: y - 18, width: 18, height: 22)
            root.addSubview(cursor)
            pointer.layer?.sublayers?.first?.position = NSPoint(x: 120, y: y)
        }
        return bitmap(of: root)
    }

    /// The picture for the README: every element once, labelled.
    private static func hero() -> NSBitmapImageRep {
        let finder = AppRef(bundleID: "com.apple.finder", name: "Finder")
        let safari = AppRef(bundleID: "com.apple.Safari", name: "Safari")
        let stream = KeyStream()
        stream.keymaps = KeymapIndex(folders: [Resources.folder.appending(path: "Keymaps")])
        for _ in 0..<3 { stream.press(Press(modifiers: .command, key: "z"), app: finder) }
        stream.press(Press(modifiers: [.command, .shift], key: "t"), app: safari)
        for letter in "hello there" { stream.press(Press(key: "x", text: String(letter)), app: safari) }
        stream.press(Press(key: "return"), app: safari)
        stream.click("Click", modifiers: .command, app: safari)

        let size = NSSize(width: 800, height: 450)
        let root = NSView(frame: NSRect(origin: .zero, size: size))
        let host = NSHostingView(rootView: HeroView(entries: stream.entries))
        host.frame = root.frame
        root.addSubview(host)
        for (index, y) in HeroView.pointerRows.enumerated() {
            let point = NSPoint(x: HeroView.pointerX, y: size.height - y)
            let view = PointerView(frame: root.frame)
            root.addSubview(view)
            view.move(to: point)
            if index == 1 { view.press(.left, at: point) }
            if index == 2 { view.press(.right, at: point) }
            let image = NSImage(size: NSCursor.arrow.image.size)
            if let sharpest = NSCursor.arrow.image.representations.max(by: { $0.pixelsWide < $1.pixelsWide }) {
                image.addRepresentation(sharpest)
            }
            let cursor = NSImageView(image: image)
            let tip = NSCursor.arrow.hotSpot
            cursor.frame = NSRect(
                x: point.x - tip.x, y: point.y - image.size.height + tip.y, width: image.size.width, height: image.size.height)
            root.addSubview(cursor)
        }
        return bitmap(of: root)
    }

    private static func settings(page: Int) -> NSBitmapImageRep {
        let model = Settings()
        let host = NSHostingView(rootView: SettingsView(settings: model))
        host.frame = NSRect(x: 0, y: 0, width: 540, height: 600)
        let bitmap = bitmap(of: host) {
            model.tab = SettingsTab.allCases[page]
        }
        return bitmap
    }

    private static func bitmap(of view: NSView, prepare: () -> Void = {}) -> NSBitmapImageRep {
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        prepare()
        RunLoop.main.run(until: Date() + 0.5)
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = view.bounds.size
        // Displays may be 1x, the pictures are 2x.
        func sharpen(_ layer: CALayer) {
            let isImage = layer.contents.map { CFGetTypeID($0 as CFTypeRef) == CGImage.typeID } ?? false
            if !isImage {
                layer.contentsScale = 2
                layer.setNeedsDisplay()
            }
            layer.sublayers?.forEach(sharpen)
        }
        view.layer.map(sharpen)
        view.displayIfNeeded()
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }
}

private struct HeroView: View {
    static let pointerX: CGFloat = 560
    static let pointerRows: [CGFloat] = [190, 276, 362]
    let entries: [KeyEntry]

    var body: some View {
        var prefs = Preferences()
        prefs.fontSize = 22
        let light = Color(nsColor: NSColor(hex: "#EDEDED"))
        return ZStack(alignment: .topLeading) {
            Color.black
            Text("Show your keys and clicks on screen")
                .font(.geist(36, .semibold)).tracking(-1.4).foregroundStyle(light)
                .offset(x: 56, y: 56)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(entries) { KeyEntryView(entry: $0, prefs: prefs) }
            }.offset(x: 56, y: 160)
            ForEach(Array(zip(Self.pointerRows, ["Pointer", "Click", "Right click"])), id: \.1) { y, label in
                Text(label).font(.geist(18)).foregroundStyle(Color(nsColor: NSColor(hex: "#A1A1A1")))
                    .frame(height: 24).offset(x: Self.pointerX + 56, y: y - 12)
            }
        }
    }
}

private extension NSBitmapImageRep {
    func write(to url: URL) {
        try? representation(using: .png, properties: [:])?.write(to: url)
    }
}
