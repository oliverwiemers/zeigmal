import AppKit

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller

if let index = CommandLine.arguments.firstIndex(of: "--render"), index + 1 < CommandLine.arguments.count {
    // Draws sample overlays and the settings into PNG files, to check the look without screen recording.
    Render.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
} else {
    app.setActivationPolicy(.accessory)
    app.run()
}
