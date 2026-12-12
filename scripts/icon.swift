// Draws Resources/AppIcon.icns: a pointer with its amber halo on a dark keycap.
// Run: swift scripts/icon.swift
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func draw(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()

    let key = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    color(0x0A0A0A).setFill()
    key.fill()
    let top = NSBezierPath(roundedRect: NSRect(x: 172, y: 196, width: 680, height: 656), xRadius: 128, yRadius: 128)
    color(0x1A1A1A).setFill()
    top.fill()
    color(0x3A3A3A).setStroke()
    top.lineWidth = 8
    top.stroke()

    let halo = NSBezierPath(ovalIn: NSRect(x: 292, y: 304, width: 440, height: 440))
    color(0xF5A524, 0.35).setFill()
    halo.fill()
    color(0xF5A524).setStroke()
    halo.lineWidth = 28
    halo.stroke()

    // Pointer, tip in the centre of the halo.
    let pointer = NSBezierPath()
    let points: [(CGFloat, CGFloat)] = [(0, 0), (0, -300), (70, -236), (118, -344), (176, -318), (128, -212), (222, -212)]
    pointer.move(to: NSPoint(x: 470, y: 590))
    for (x, y) in points.dropFirst() { pointer.line(to: NSPoint(x: 470 + x, y: 590 + y)) }
    pointer.close()
    pointer.lineJoinStyle = .round
    pointer.lineWidth = 36
    color(0x0A0A0A).setStroke()
    pointer.stroke()
    color(0xEDEDED).setFill()
    pointer.fill()
    return bitmap.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appending(path: "icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", root.appending(path: "Resources/AppIcon.icns").path]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
