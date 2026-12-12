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

    func update(_ prefs: Preferences) { model.prefs = prefs }

    func show(_ entries: [KeyEntry]) {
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
            let host = NSHostingView(rootView: KeyOverlayView(model: model))
            host.sizingOptions = []
            window = OverlayWindow(frame: screen.visibleFrame, content: host)
        }
        window?.setFrame(screen.visibleFrame, display: true)
        window?.orderFrontRegardless()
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
        .padding(.horizontal, size * 0.5)
        .frame(minHeight: size * 2)
        .background {
            RoundedRectangle(cornerRadius: size * 0.45, style: .continuous)
                .fill(Color(nsColor: NSColor(hex: prefs.backgroundColor)).opacity(prefs.backgroundOpacity))
                .strokeBorder(text.opacity(0.18), lineWidth: 1)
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
