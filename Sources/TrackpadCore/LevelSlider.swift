/// Follows a brightness or volume level during a slide.
///
/// It keeps the exact position but reports only changes big enough to matter, so the system and
/// the map are not updated for every tiny finger movement.
public struct LevelSlider: Sendable {
    static let step = 0.005

    private var exact: Double
    private var reported: Double

    public init(_ level: Double) {
        exact = level
        reported = level
    }

    /// `newLevel` is nil when nothing needs updating. `reachedLimit` is true only on arrival at 0 or 1.
    public mutating func move(by delta: Double) -> (newLevel: Double?, reachedLimit: Bool) {
        let previous = exact
        exact = min(max(exact + delta, 0), 1)
        let atLimit = exact == 0 || exact == 1
        guard exact != reported, atLimit || abs(exact - reported) >= Self.step else { return (nil, false) }
        reported = exact
        return (exact, atLimit && previous != exact)
    }
}
