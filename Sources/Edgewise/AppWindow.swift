import AppKit
import SwiftUI

/// An ordinary window for a menu bar app: created once, then reused.
final class AppWindow: NSObject, NSWindowDelegate {
    var onClose: (() -> Void)?

    private let title: String
    /// nil makes the window as tall as its content.
    private let maximumHeight: CGFloat?
    private var window: NSWindow?

    init(title: String, maximumHeight: CGFloat? = nil) {
        self.title = title
        self.maximumHeight = maximumHeight
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show<Content: View>(_ makeContent: () -> Content) {
        if window == nil {
            let controller = NSHostingController(rootView: makeContent())
            let window = NSWindow(contentViewController: controller)
            window.title = title
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            if let maximumHeight {
                let available = (NSScreen.main?.visibleFrame.height ?? 800) - 60
                window.setContentSize(NSSize(width: controller.view.fittingSize.width,
                                             height: min(maximumHeight, available)))
            }
            window.center()
            self.window = window
        }
        bringToFront()
    }

    func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}
