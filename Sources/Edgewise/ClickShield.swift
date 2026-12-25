import AppKit

/// A tiny, practically invisible window under the pointer that soaks up clicks and scrolling.
///
/// Without the Accessibility permission the app cannot stop a tap on the trackpad from also clicking.
/// The pointer is held still during a gesture, so a window right under it catches those clicks instead.
final class ClickShield {
    private final class CatchingView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func rightMouseDown(with event: NSEvent) {}
        override func otherMouseDown(with event: NSEvent) {}
        override func scrollWheel(with event: NSEvent) {}
    }

    private static let size = CGSize(width: 40, height: 40)
    private let panel: NSPanel
    private var pendingHide: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        // Clicks fall through a fully transparent window.
        panel.backgroundColor = NSColor(white: 0, alpha: 0.01)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = CatchingView()
        panel.setAccessibilityElement(false)
    }

    func show() {
        pendingHide?.cancel()
        let pointer = NSEvent.mouseLocation
        panel.setFrameOrigin(CGPoint(x: pointer.x - Self.size.width / 2, y: pointer.y - Self.size.height / 2))
        panel.orderFrontRegardless()
    }

    /// Waits a moment: a tap-to-click arrives shortly after the finger lifts.
    func hide() {
        guard panel.isVisible else { return }
        pendingHide?.cancel()
        let work = DispatchWorkItem { [panel] in panel.orderOut(nil) }
        pendingHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }
}
