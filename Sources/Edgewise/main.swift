import AppKit

let arguments = CommandLine.arguments
if arguments.contains("--diagnose") {
    Diagnostics.printReport()
} else if let index = arguments.firstIndex(of: "--render-map"), index + 1 < arguments.count {
    try MainActor.assumeIsolated { try Diagnostics.renderMap(to: arguments[index + 1]) }
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
