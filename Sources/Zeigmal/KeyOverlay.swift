import AppKit
import Observation
import SwiftUI
import ZeigmalCore

@MainActor @Observable
final class KeyOverlayModel {
    var entries: [KeyEntry] = []
    var prefs = Preferences()
}

/// The key display. One window covers the display, SwiftUI places the lines inside it.
@MainActor
final class KeyOverlay {
    private let model = KeyOverlayModel()
    private var window: OverlayWindow?
    private var hiding: DispatchWorkItem?
    private static let fade = 0.25
    /// Lines that arrived while the display is being moved.
    private var waiting: [KeyEntry] = []
    private var onMoved: ((Position) -> Void)?
    var isMoving: Bool { onMoved != nil }

    func update(_ prefs: Preferences) { model.prefs = prefs }

    /// Shows one line to drag. Letting go of the mouse ends it, and so does a click next to the line.
    func move(_ sample: KeyEntry, done: @escaping (Position) -> Void) {
        guard !isMoving else { return }
        waiting = model.entries
        show([sample])
        place()
        onMoved = done
        window?.ignoresMouseEvents = false
    }

    private func endMove() {
        guard let done = onMoved else { return }
        onMoved = nil
        window?.ignoresMouseEvents = true
        show(waiting)
        waiting = []
        done(model.prefs.position)
    }

    func show(_ entries: [KeyEntry]) {
        guard !isMoving else {
            waiting = entries
            return
        }
        // Pick the display when the first line appears, so lines never jump while they are visible.
        if model.entries.isEmpty, !entries.isEmpty { place() }
        withAnimation(.easeOut(duration: entries.count < model.entries.count ? Self.fade : 0.08)) { model.entries = entries }
        hiding?.cancel()
        guard entries.isEmpty, window?.isVisible == true else { return }
        // Take the empty window off screen once the last line has faded.
        let hide = DispatchWorkItem { [weak self] in self?.window?.orderOut(nil) }
        hiding = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fade + 0.1, execute: hide)
    }

    private func place() {
        let pointer = NSEvent.mouseLocation
        let underPointer = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
        guard let screen = model.prefs.display == .pointer ? underPointer ?? NSScreen.screens.first : NSScreen.screens.first
        else { return }
        if window == nil {
            let host = KeyOverlayHost(rootView: KeyOverlayView(model: model))
            host.onDrag = { [weak self] frame, bounds in
                guard let self else { return }
                model.prefs.position = model.prefs.position.moved(to: frame, in: bounds)
            }
            host.onRelease = { [weak self] in self?.endMove() }
            host.sizingOptions = []
            window = OverlayWindow(frame: screen.visibleFrame, content: host)
        }
        window?.setFrame(screen.visibleFrame, display: true)
        window?.orderFrontRegardless()
    }
}

/// Takes the mouse only while the display is being moved; otherwise its window lets every click through.
final class KeyOverlayHost: NSHostingView<KeyOverlayView> {
    var onDrag: ((CGRect, CGSize) -> Void)?
    var onRelease: (() -> Void)?
    private var grab: (line: CGRect, pointer: NSPoint)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { self }

    override func mouseDown(with event: NSEvent) {
        let model = rootView.model
        guard let entry = model.entries.last else { return }
        let size = NSHostingView(rootView: KeyEntryView(entry: entry, prefs: model.prefs)).fittingSize
        let line = model.prefs.position.frame(of: size, in: bounds.size)
        let pointer = convert(event.locationInWindow, from: nil)
        grab = line.contains(pointer) ? (line, pointer) : nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let grab else { return }
        let pointer = convert(event.locationInWindow, from: nil)
        onDrag?(grab.line.offsetBy(dx: pointer.x - grab.pointer.x, dy: pointer.y - grab.pointer.y), bounds.size)
    }

    override func mouseUp(with event: NSEvent) {
        grab = nil
        onRelease?()
    }
}

struct KeyOverlayView: View {
    let model: KeyOverlayModel

    var body: some View {
        let prefs = model.prefs
        VStack(alignment: alignment.horizontal, spacing: prefs.fontSize * 0.35) {
            // The newest line stays closest to the screen edge.
            ForEach(prefs.anchor.isTop ? model.entries.reversed() : model.entries) { entry in
                KeyEntryView(entry: entry, prefs: prefs).transition(.opacity)
            }
        }
        .padding(.horizontal, prefs.marginX)
        .padding(.vertical, prefs.marginY)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private var alignment: Alignment {
        switch model.prefs.anchor {
        case .topLeft: .topLeading
        case .topCenter: .top
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomCenter: .bottom
        case .bottomRight: .bottomTrailing
        }
    }
}

struct KeyEntryView: View {
    let entry: KeyEntry
    let prefs: Preferences

    private var size: CGFloat { prefs.fontSize }
    private var text: Color { Color(nsColor: NSColor(hex: prefs.textColor)) }
    private var isPill: Bool { prefs.shape == .pill }
    private var isMarked: Bool { isPill && entry.isClick }

    var body: some View {
        HStack(spacing: size * 0.4) {
            if prefs.showAppIcon, let icon = AppIcons.icon(for: entry.app?.bundleID) {
                Image(nsImage: icon).resizable().frame(width: size * 1.15, height: size * 1.15)
            }
            HStack(spacing: size * 0.3) {
                ForEach(Array(entry.parts.enumerated()), id: \.offset) { _, part in
                    switch part {
                    case let .text(typed):
                        Text(prefs.showSpaces ? typed.replacingOccurrences(of: " ", with: "␣") : typed)
                            .font(.geist(size, .medium))
                    case let .caps(caps, count):
                        HStack(spacing: size * 0.14) {
                            ForEach(Array(caps.enumerated()), id: \.offset) { _, cap in keycap(cap) }
                            if count > 1 {
                                Text("×\(count)").font(.geistMono(size * 0.7, .medium)).foregroundStyle(Color.amber)
                                    .padding(.leading, size * 0.1)
                            }
                        }
                    }
                }
            }
            if prefs.showNames, let name = entry.name {
                Text(name).font(.geist(size * 0.72)).opacity(0.7)
            }
        }
        .foregroundStyle(text)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, size * (isPill ? 0.7 : 0.5))
        .frame(minHeight: size * 2)
        .background {
            // The continuous style leaves stray lines at the ends when the corners take up the whole height.
            RoundedRectangle(cornerRadius: size * (isPill ? 1 : 0.45), style: isPill ? .circular : .continuous)
                .fill(Color(nsColor: NSColor(hex: prefs.backgroundColor)).opacity(prefs.backgroundOpacity))
                .strokeBorder(
                    isMarked ? Color(nsColor: NSColor(hex: prefs.clickBorderColor)) : text.opacity(0.18),
                    lineWidth: isMarked ? max(1.5, size / 16) : 1)
        }
    }

    private func keycap(_ label: String) -> some View {
        Text(label)
            .font(.geist(size * (label.count > 1 ? 0.62 : 0.8), .medium))
            .padding(.horizontal, size * 0.22)
            .frame(minWidth: size * 1.3, minHeight: size * 1.3)
            .background {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(text.opacity(0.08))
                    .strokeBorder(text.opacity(0.28), lineWidth: 1)
            }
    }
}

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let icon = cache[bundleID] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}
