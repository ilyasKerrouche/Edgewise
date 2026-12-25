/// Decides when the hold key turns the trackpad into a control surface.
///
/// Using the key in a shortcut (such as right ⌘ + C) cancels the hold until the key is released,
/// so normal shortcuts keep working.
public struct HoldKeyState {
    public private(set) var isActive = false
    private var isDown = false

    public init() {}

    public mutating func modifiersChanged(holdKeyDown: Bool, otherModifiers: Bool, mouseButtonDown: Bool) {
        if !holdKeyDown {
            isDown = false
            isActive = false
        } else if otherModifiers {
            isDown = true
            isActive = false
        } else if !isDown {
            isDown = true
            isActive = !mouseButtonDown
        }
    }

    public mutating func otherKeyPressed() {
        isActive = false
    }
}
