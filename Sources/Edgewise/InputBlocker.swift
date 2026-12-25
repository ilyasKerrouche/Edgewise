import AppKit
import TrackpadCore

enum HoldKey: String, CaseIterable {
    case rightCommand, rightOption

    var title: String {
        switch self {
        case .rightCommand: L("Right ⌘ Command", "⌘ Command destro")
        case .rightOption: L("Right ⌥ Option", "⌥ Option destro")
        }
    }

    /// Bit that identifies the right-hand key in the event flags.
    fileprivate var deviceMask: UInt64 {
        switch self {
        case .rightCommand: 0x10
        case .rightOption: 0x40
        }
    }

    /// Bits of every other modifier, left and right, including fn. Caps Lock is ignored.
    fileprivate var otherModifiersMask: UInt64 {
        let everyDeviceModifier: UInt64 = 0x1 | 0x2 | 0x4 | 0x8 | 0x10 | 0x20 | 0x40 | 0x2000
        return (everyDeviceModifier & ~deviceMask) | CGEventFlags.maskSecondaryFn.rawValue
    }

    /// Whether the key, on either side of the keyboard, is physically down.
    var isPhysicallyDown: Bool {
        let flags = CGEventSource.flagsState(.hidSystemState)
        return flags.contains(self == .rightCommand ? .maskCommand : .maskAlternate)
    }
}

/// Watches the hold key and keeps clicks, scrolling and the pointer still while zones are in use.
final class InputBlocker {
    var holdKey: HoldKey = .rightCommand
    var onActiveChange: ((Bool) -> Void)?

    private var key = HoldKeyState()
    private var wasActive = false
    /// Always on, but sees only modifier keys.
    private var keyTap: CFMachPort?
    /// Sees typing, pointer and gestures. On only during a hold, so it costs nothing the rest of the time.
    private var inputTap: CFMachPort?
    private var watchdog: Timer?

    // Used only without the Accessibility permission.
    private var monitors: [Any] = []
    private var shield: ClickShield?
    private var keyPressesAtStart: UInt32 = 0

    private var frozenAt: CGPoint?
    private var lastHold = -Double.infinity
    private var lastContact = -Double.infinity
    /// Buttons whose press was swallowed: their release must be swallowed too.
    private var swallowedButtons: Set<Int64> = []

    /// A tap-to-click arrives shortly after the finger lifts, as does inertial scrolling.
    private static let afterContact = 0.5
    private static let holdInterval = 0.05

    /// Starts, or moves up to full control once the permission is there. Returns whether it has full control.
    ///
    /// Without the Accessibility permission it still notices the key and holds the pointer, but cannot
    /// intercept events: a small window under the pointer catches the clicks instead.
    func start() -> Bool {
        if keyTap != nil { return true }
        if AXIsProcessTrusted(), startTaps() {
            stopMonitors()
            release()
            return true
        }
        startMonitors()
        return false
    }

    private func startTaps() -> Bool {
        // The last ones are trackpad gestures, which CGEventType does not name.
        let types: [UInt32] = [
            CGEventType.keyDown, .mouseMoved, .scrollWheel,
            .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        ].map(\.rawValue) + [18, 29, 30, 31, 32, 34]
        guard let keyTap = makeTap([CGEventType.flagsChanged.rawValue]) else { return false }
        guard let inputTap = makeTap(types) else {
            CFMachPortInvalidate(keyTap)
            return false
        }
        self.keyTap = keyTap
        self.inputTap = inputTap
        updateInputTap()
        return true
    }

    /// macOS reports modifier keys to any app: from other apps to a global monitor, from our own windows to a local one.
    private func startMonitors() {
        guard monitors.isEmpty else { return }
        shield = ClickShield()
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.modifiersChanged(UInt64(event.modifierFlags.rawValue))
            },
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.modifiersChanged(UInt64(event.modifierFlags.rawValue))
                return event
            },
        ].compactMap { $0 }
    }

    private func stopMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        shield?.hide()
        shield = nil
    }

    private func makeTap(_ types: [UInt32]) -> CFMachPort? {
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1)) },
            callback: { _, type, event, context in
                let blocker = Unmanaged<InputBlocker>.fromOpaque(context!).takeUnretainedValue()
                return blocker.handle(type, event) ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    /// Stays on after the key is released until every swallowed click has been let go.
    private func updateInputTap() {
        guard let inputTap else { return }
        let needed = key.isActive || !swallowedButtons.isEmpty
        if CGEvent.tapIsEnabled(tap: inputTap) != needed { CGEvent.tapEnable(tap: inputTap, enable: needed) }
    }

    func stop() {
        // Invalidating a tap also removes it from the run loop.
        if let keyTap { CFMachPortInvalidate(keyTap) }
        if let inputTap { CFMachPortInvalidate(inputTap) }
        keyTap = nil
        inputTap = nil
        stopMonitors()
        swallowedButtons = []
        release()
    }

    /// Call whenever fingers are on the trackpad during a hold.
    func trackpadTouched() {
        guard key.isActive else { return }
        lastContact = ProcessInfo.processInfo.systemUptime
        if frozenAt == nil {
            frozenAt = CGEvent(source: nil)?.location
            holdPointer()
            shield?.show()
        } else if lastContact - lastHold > Self.holdInterval {
            holdPointer()
        }
    }

    /// Puts the pointer back where it was. Swallowing the events is not enough, because macOS moves
    /// the pointer before apps see them, and CGAssociateMouseAndMouseCursorPosition(0) only works for
    /// the app in front. After each warp macOS also ignores pointer movement for about 0.25 seconds,
    /// so repeating it more often than that keeps the pointer still.
    private func holdPointer() {
        guard let frozenAt else { return }
        CGWarpMouseCursorPosition(frozenAt)
        lastHold = ProcessInfo.processInfo.systemUptime
    }

    private func release() {
        key = HoldKeyState()
        publish()
    }

    private func publish() {
        guard key.isActive != wasActive else { return }
        wasActive = key.isActive
        updateInputTap()
        if wasActive {
            // If the key release is missed, for example in a password field, do not stay stuck.
            // Without the taps this is also how a shortcut such as right ⌘ + C is noticed: macOS tells
            // any app how many keys were pressed, though not which ones.
            keyPressesAtStart = Self.keyPressCount
            watchdog = Timer.scheduledTimer(withTimeInterval: keyTap == nil ? 0.05 : 0.25, repeats: true) { [weak self] _ in
                guard let self else { return }
                if !self.holdKey.isPhysicallyDown {
                    self.release()
                } else if self.keyTap == nil, Self.keyPressCount != self.keyPressesAtStart {
                    self.key.otherKeyPressed()
                    self.publish()
                }
            }
        } else {
            watchdog?.invalidate()
            watchdog = nil
            unfreezePointer()
            shield?.hide()
        }
        onActiveChange?(wasActive)
    }

    private static var keyPressCount: UInt32 {
        CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown)
    }

    private func unfreezePointer() {
        guard let point = frozenAt else { return }
        frozenAt = nil
        // Long after the last touch, any movement comes from an external mouse: leave it alone.
        let isRecent = ProcessInfo.processInfo.systemUptime - lastContact < Self.afterContact
        if isRecent, let now = CGEvent(source: nil)?.location, hypot(now.x - point.x, now.y - point.y) > 1 {
            CGWarpMouseCursorPosition(point)
        }
        // Ends the pause that follows a warp, so the pointer responds again at once.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func modifiersChanged(_ flags: UInt64) {
        key.modifiersChanged(
            holdKeyDown: flags & holdKey.deviceMask != 0,
            otherModifiers: flags & holdKey.otherModifiersMask != 0,
            mouseButtonDown: CGEventSource.buttonState(.hidSystemState, button: .left)
                || CGEventSource.buttonState(.hidSystemState, button: .right))
        publish()
    }

    /// Returns whether the event should reach the other apps.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == syntheticEventTag { return true }

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The second type also arrives when this class turns the input tap off itself.
            if type == .tapDisabledByTimeout { release() }
            if AXIsProcessTrusted() {
                if let keyTap, !CGEvent.tapIsEnabled(tap: keyTap) { CGEvent.tapEnable(tap: keyTap, enable: true) }
                updateInputTap()
            }
            return true

        case .flagsChanged:
            modifiersChanged(event.flags.rawValue)
            return true

        case .keyDown:
            key.otherKeyPressed()
            publish()
            return true

        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            let wasSwallowed = swallowedButtons.remove(event.getIntegerValueField(.mouseEventButtonNumber)) != nil
            // Not from inside the callback of the tap it may turn off.
            if wasSwallowed { DispatchQueue.main.async { self.updateInputTap() } }
            return !wasSwallowed

        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            guard shouldBlock else { return true }
            swallowedButtons.insert(event.getIntegerValueField(.mouseEventButtonNumber))
            return false

        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            guard shouldBlock || !swallowedButtons.isEmpty else { return true }
            holdPointer()
            return false

        case .mouseMoved:
            if shouldBlock {
                holdPointer()
                return false
            }
            // An external mouse took over: do not pull the pointer back when the key is released.
            frozenAt = nil
            return true

        default:
            return !shouldBlock
        }
    }

    /// Only input that comes with a finger on the trackpad is blocked, so an external mouse still clicks.
    private var shouldBlock: Bool {
        key.isActive && ProcessInfo.processInfo.systemUptime - lastContact < Self.afterContact
    }
}
