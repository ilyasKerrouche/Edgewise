/// A finger on the trackpad. Coordinates are 0...1 with the origin at the bottom left.
public struct Touch: Equatable, Sendable {
    public let id: Int
    public let x: Double
    public let y: Double

    public init(id: Int, x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }

    /// False for values no finger can produce, NaN included. The trackpad may report a little past its edge.
    public var isPlausible: Bool {
        let range = -0.5...1.5
        return range.contains(x) && range.contains(y)
    }
}

public enum Zone: Hashable, Sendable {
    /// One of the tap buttons along the top edge, numbered from the left.
    case button(Int)
    /// Left edge.
    case brightness
    /// Right edge.
    case volume
    /// Bottom edge.
    case seek
}

public enum ZoneLayout {
    public static let buttonCount = 5
    public static let topHeight = 0.22
    public static let bottomHeight = 0.20
    public static let sideWidth = 0.15

    /// The zone under a point, or nil in the free area in the middle.
    public static func zone(x: Double, y: Double) -> Zone? {
        if y >= 1 - topHeight {
            return .button(min(max(Int(x * Double(buttonCount)), 0), buttonCount - 1))
        }
        if y <= bottomHeight { return .seek }
        if x <= sideWidth { return .brightness }
        if x >= 1 - sideWidth { return .volume }
        return nil
    }
}
