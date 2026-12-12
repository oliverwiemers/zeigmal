import AppKit
import ZeigmalCore

/// The halo around the pointer and the rings on clicks, drawn by one click-through window per display.
@MainActor
final class PointerOverlay {
    enum Button { case left, right }

    private var windows: [(window: OverlayWindow, view: PointerView)] = []
    private var prefs = Preferences()

    func update(_ prefs: Preferences) {
        self.prefs = prefs
        let isNeeded = prefs.haloEnabled || prefs.clicksEnabled
        if isNeeded == windows.isEmpty { rebuild() } else { windows.forEach { $0.view.prefs = prefs } }
    }

    /// Also needed when displays are added, removed or rearranged.
    func rebuild() {
        windows.forEach { $0.window.close() }
        windows = []
        guard prefs.haloEnabled || prefs.clicksEnabled else { return }
        for screen in NSScreen.screens {
            let view = PointerView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.prefs = prefs
            let window = OverlayWindow(frame: screen.frame, content: view)
            window.orderFrontRegardless()
            windows.append((window, view))
        }
        move(to: NSEvent.mouseLocation)
    }

    func move(to point: NSPoint) {
        for (window, view) in windows { view.move(to: local(point, in: window)) }
    }

    func press(_ button: Button, at point: NSPoint) {
        for (window, view) in windows { view.press(button, at: local(point, in: window)) }
    }

    func release(_ button: Button) {
        for (_, view) in windows { view.release(button) }
    }

    private func local(_ point: NSPoint, in window: NSWindow) -> NSPoint {
        NSPoint(x: point.x - window.frame.minX, y: point.y - window.frame.minY)
    }
}

final class PointerView: NSView {
    var prefs = Preferences() { didSet { styleHalo() } }
    private let halo = CALayer()
    private var held: [PointerOverlay.Button: CALayer] = [:]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(halo)
        styleHalo()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func styleHalo() {
        withoutAnimation {
            halo.isHidden = !prefs.haloEnabled
            halo.bounds.size = CGSize(width: prefs.haloSize, height: prefs.haloSize)
            halo.cornerRadius = prefs.haloSize / 2
            halo.backgroundColor = NSColor(hex: prefs.haloColor).withAlphaComponent(prefs.haloOpacity).cgColor
        }
    }

    func move(to point: NSPoint) {
        withoutAnimation {
            halo.position = point
            held.values.forEach { $0.position = point }
        }
    }

    /// Left: one ring. Right: two rings, so the difference does not depend on colour.
    func press(_ button: PointerOverlay.Button, at point: NSPoint) {
        guard prefs.clicksEnabled else { return }
        held.removeValue(forKey: button)?.removeFromSuperlayer()
        let ring = CALayer()
        ring.bounds.size = CGSize(width: prefs.clickSize, height: prefs.clickSize)
        ring.position = point
        ring.opacity = Float(prefs.clickOpacity)
        let color = NSColor(hex: prefs.clickColor)
        let width = max(2, prefs.clickSize / 14)
        for inset in button == .left ? [0] : [0, width * 2] {
            let circle = CAShapeLayer()
            circle.path = CGPath(
                ellipseIn: ring.bounds.insetBy(dx: width / 2 + inset, dy: width / 2 + inset), transform: nil)
            circle.fillColor = inset == 0 ? color.withAlphaComponent(0.25).cgColor : nil
            circle.strokeColor = color.cgColor
            circle.lineWidth = width
            ring.addSublayer(circle)
        }
        withoutAnimation { layer?.addSublayer(ring) }
        held[button] = ring
    }

    /// The ring stays while the button is down and fades once it is released.
    func release(_ button: PointerOverlay.Button) {
        guard let ring = held.removeValue(forKey: button) else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(prefs.clickDuration)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { ring.removeFromSuperlayer() } }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = ring.opacity
        fade.toValue = 0
        ring.add(fade, forKey: "fade")
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 1
            grow.toValue = 1.5
            grow.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.add(grow, forKey: "grow")
        }
        ring.opacity = 0
        CATransaction.commit()
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}
