/// Drops trackpad frames that arrive faster than a 60 Hz screen can show them.
///
/// A frame where a finger lands or lifts always passes, so no tap is lost. Nothing is lost when a
/// finger stops either: the trackpad keeps sending frames for as long as it is touched.
public struct FrameLimiter: Sendable {
    static let interval = 0.015

    private var lastTime = -Double.infinity
    private var lastIDs: [Int] = []

    public init() {}

    public mutating func accepts(_ touches: [Touch], time: Double) -> Bool {
        let ids = touches.map(\.id)
        guard ids != lastIDs || time - lastTime >= Self.interval else { return false }
        lastTime = time
        lastIDs = ids
        return true
    }
}
