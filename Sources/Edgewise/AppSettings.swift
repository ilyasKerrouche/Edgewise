import Foundation
import TrackpadCore

/// The user's preferences: saved as soon as they change, and shared by the menu, the window and the controller.
final class AppSettings: ObservableObject {
    @Published var isEnabled: Bool { didSet { save(isEnabled, "enabled") } }
    @Published var showsMap: Bool { didSet { save(showsMap, "showsMap") } }
    @Published var vibrates: Bool { didSet { save(vibrates, "vibrates") } }
    @Published var holdKey: HoldKey { didSet { save(holdKey.rawValue, "holdKey") } }
    @Published var speed: SlideSpeed { didSet { save(speed.rawValue, "speed") } }
    @Published var mapPosition: MapPosition { didSet { save(mapPosition.rawValue, "mapPosition") } }
    @Published var buttons: [ButtonAction] { didSet { save(buttons.map(\.rawValue), "buttons") } }

    var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: "hasSeenWelcome") }
        set { defaults.set(newValue, forKey: "hasSeenWelcome") }
    }

    /// Called after every change.
    var onChange: (() -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap(T.init) ?? fallback
        }
        isEnabled = defaults.object(forKey: "enabled") as? Bool ?? true
        showsMap = defaults.object(forKey: "showsMap") as? Bool ?? true
        vibrates = defaults.object(forKey: "vibrates") as? Bool ?? true
        holdKey = value("holdKey", .rightCommand)
        speed = value("speed", .normal)
        mapPosition = value("mapPosition", .bottom)
        buttons = ButtonAction.buttons(fromSaved: defaults.stringArray(forKey: "buttons") ?? [])
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}
