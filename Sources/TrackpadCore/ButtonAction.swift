/// What a top button does. The raw value is what gets saved in the preferences.
public enum ButtonAction: Hashable, RawRepresentable, Sendable {
    public enum BuiltIn: String, CaseIterable, Sendable {
        case notes, screenshot, showDesktop, missionControl
        case playPause, previousTrack, nextTrack, mute
        case nothing
    }

    case builtIn(BuiltIn)
    /// Opens the app at this path.
    case app(String)

    private static let appPrefix = "app:"

    public init?(rawValue: String) {
        if rawValue.hasPrefix(Self.appPrefix), rawValue.count > Self.appPrefix.count {
            self = .app(String(rawValue.dropFirst(Self.appPrefix.count)))
        } else if let action = BuiltIn(rawValue: rawValue) {
            self = .builtIn(action)
        } else {
            return nil
        }
    }

    public var rawValue: String {
        switch self {
        case .builtIn(let action): action.rawValue
        case .app(let path): Self.appPrefix + path
        }
    }

    public static let defaults: [ButtonAction] =
        [.notes, .screenshot, .showDesktop, .playPause, .mute].map(ButtonAction.builtIn)

    /// Reads saved buttons, using the default wherever an entry is missing or unknown.
    public static func buttons(fromSaved saved: [String]) -> [ButtonAction] {
        defaults.enumerated().map { index, fallback in
            index < saved.count ? ButtonAction(rawValue: saved[index]) ?? fallback : fallback
        }
    }
}
