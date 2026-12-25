public enum GestureEvent: Equatable, Sendable {
    case began(Zone)
    /// Relative change for brightness or volume; 1.0 is the full range.
    case slide(Zone, Double)
    /// One step through a video: -1 back, +1 forward.
    case seek(Int)
    case tap(Int)
    case ended
}

/// How far a slide goes for the same finger movement.
public enum SlideSpeed: String, CaseIterable, Sendable {
    case slow, normal, fast

    var factor: Double {
        switch self {
        case .slow: 0.5
        case .normal: 1
        case .fast: 2
        }
    }
}

/// Makes slow slides precise and quick ones far-reaching, like pointer acceleration.
enum SlideAcceleration {
    /// Finger speed, in trackpad heights per second, and how much it multiplies the slide.
    private static let slow = (speed: 0.15, factor: 0.25)
    private static let medium = (speed: 0.6, factor: 1.0)
    private static let quick = (speed: 1.8, factor: 2.0)

    static func factor(speed: Double) -> Double {
        if speed <= slow.speed { return slow.factor }
        if speed >= quick.speed { return quick.factor }
        let (from, to) = speed < medium.speed ? (slow, medium) : (medium, quick)
        return from.factor + (to.factor - from.factor) * (speed - from.speed) / (to.speed - from.speed)
    }
}

/// Turns raw finger positions into gestures while the hold key is down.
///
/// One finger drives at a time, and it stays bound to the zone where it landed.
public struct GestureEngine {
    static let tapMaxDuration = 0.5
    static let tapMaxTravel = 0.06
    static let slideDeadZone = 0.015
    static let slideGain = 1.6
    static let seekStep = 0.07

    private struct Track {
        let id: Int
        let zone: Zone
        let startX: Double
        let startY: Double
        let startTime: Double
        var canTap: Bool
        var isSliding = false
        var anchor: Double
        var lastTime: Double
        /// Smoothed finger speed; nil until the first movement of the slide.
        var fingerSpeed: Double?
    }

    public var speed = SlideSpeed.normal

    private var track: Track?
    private var seen: Set<Int> = []
    private var resting: Set<Int> = []

    public init() {}

    /// Starts a new hold. Fingers already on the trackpad may slide, but lifting them is not a tap.
    public mutating func begin(restingTouches: Set<Int> = []) {
        track = nil
        seen = []
        resting = restingTouches
    }

    public mutating func process(_ touches: [Touch], time: Double) -> [GestureEvent] {
        var events: [GestureEvent] = []

        if let current = track {
            if let touch = touches.first(where: { $0.id == current.id }) {
                events += update(current, with: touch, time: time)
            } else {
                if case .button(let index) = current.zone, current.canTap,
                   time - current.startTime <= Self.tapMaxDuration {
                    events.append(.tap(index))
                }
                events.append(.ended)
                track = nil
            }
        }

        // Every finger gets one chance, when it lands: drifting into a zone later does nothing.
        for touch in touches where !seen.contains(touch.id) && track == nil {
            guard let zone = ZoneLayout.zone(x: touch.x, y: touch.y) else { continue }
            track = Track(id: touch.id, zone: zone, startX: touch.x, startY: touch.y,
                          startTime: time, canTap: !resting.contains(touch.id),
                          anchor: zone == .seek ? touch.x : touch.y, lastTime: time)
            events.append(.began(zone))
        }

        let present = Set(touches.map(\.id))
        seen = present
        resting.formIntersection(present)
        return events
    }

    private mutating func update(_ current: Track, with touch: Touch, time: Double) -> [GestureEvent] {
        var next = current
        next.lastTime = time
        defer { track = next }

        switch current.zone {
        case .button:
            let dx = touch.x - current.startX, dy = touch.y - current.startY
            if (dx * dx + dy * dy).squareRoot() > Self.tapMaxTravel { next.canTap = false }
            return []

        case .brightness, .volume:
            if !current.isSliding {
                guard abs(touch.y - current.anchor) > Self.slideDeadZone else { return [] }
                next.isSliding = true
                next.anchor = touch.y
                return []
            }
            let delta = touch.y - current.anchor
            let measured = abs(delta) / max(time - current.lastTime, 0.001)
            // Averaging absorbs the jitter between one frame and the next.
            let fingerSpeed = current.fingerSpeed.map { $0 * 0.6 + measured * 0.4 } ?? measured
            next.fingerSpeed = fingerSpeed
            guard delta != 0 else { return [] }
            next.anchor = touch.y
            let gain = Self.slideGain * speed.factor * SlideAcceleration.factor(speed: fingerSpeed)
            return [.slide(current.zone, delta * gain)]

        case .seek:
            // The tolerance absorbs floating-point error at exact step boundaries.
            let step = Self.seekStep / speed.factor
            let steps = Int((touch.x - current.anchor) / step * (1 + 1e-9))
            next.anchor += Double(steps) * step
            return Array(repeating: .seek(steps.signum()), count: abs(steps))
        }
    }
}
