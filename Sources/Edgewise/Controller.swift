import AppKit
import TrackpadCore

/// Connects the hold key, the trackpad, the system controls and the on-screen map.
final class Controller {
    /// Called on every hold and on every volume or brightness slide.
    var onHold: (() -> Void)?
    var onSlide: (() -> Void)?

    private let blocker = InputBlocker()
    private var showsMap = true
    private var vibrates = true
    private let trackpad = TrackpadReader.shared
    private let model = MapModel()
    private lazy var panel = MapPanel(model: model)
    private var engine = GestureEngine()
    private var limiter = FrameLimiter()
    private var slider: LevelSlider?

    private var pendingExpand: DispatchWorkItem?
    private var pendingConfirmationEnd: DispatchWorkItem?
    private var confirmedAt = -Double.infinity
    /// People often let go of the key right after a tap: keep the map long enough to read what happened.
    private static let confirmationMinimum = 0.8
    private static let confirmationDuration = 1.4
    /// Between two slides in a row the compact bar stays.
    private static let expandDelay = 0.6

    init() {
        blocker.onActiveChange = { [weak self] in self?.setActive($0) }
        trackpad.onTouches = { [weak self] in self?.handle($0, time: $1) }
    }

    func apply(_ settings: AppSettings) {
        showsMap = settings.showsMap
        vibrates = settings.vibrates
        blocker.holdKey = settings.holdKey
        engine.speed = settings.speed
        if model.position != settings.mapPosition { model.position = settings.mapPosition }
        if model.buttons != settings.buttons { model.buttons = settings.buttons }
    }

    /// Starts, or moves up to full control once the permission is there. Returns whether it has full control.
    func start() -> Bool {
        let hasFullControl = blocker.start()
        model.canSeek = hasFullControl
        if trackpad.deviceCount == 0 { trackpad.restart() }
        _ = panel // Prepares the map before it is first needed.
        return hasFullControl
    }

    func stop() {
        blocker.stop()
        trackpad.stop()
    }

    private func setActive(_ active: Bool) {
        trackpad.isDelivering = active
        model.activeZone = nil
        slider = nil
        panel.setFingers([])
        pendingExpand?.cancel()
        guard active else {
            // The compact bar, if showing, stays as it is while it fades out.
            return panel.hide(after: confirmedAt + Self.confirmationMinimum - ProcessInfo.processInfo.systemUptime)
        }
        onHold?()
        model.setCompactZone(nil, animated: false)
        endConfirmation()

        let resting = trackpad.currentTouches
        limiter = FrameLimiter()
        engine.begin(restingTouches: Set(resting.map(\.id)))
        if !resting.isEmpty { blocker.trackpadTouched() }
        if showsMap {
            model.refreshLevels()
            panel.show()
        }
    }

    private func handle(_ touches: [Touch], time: Double) {
        // A frame may still be in the queue when the key is released.
        guard trackpad.isDelivering, limiter.accepts(touches, time: time) else { return }
        if !touches.isEmpty { blocker.trackpadTouched() }
        if showsMap { panel.setFingers(touches.map { CGPoint(x: $0.x, y: $0.y) }) }

        var feelsClick = false
        for event in engine.process(touches, time: time) where perform(event) { feelsClick = true }
        if feelsClick, vibrates {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func confirm(_ text: String, button: Int) {
        confirmedAt = ProcessInfo.processInfo.systemUptime
        model.confirmation = Confirmation(button: button, text: text)
        pendingConfirmationEnd?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endConfirmation() }
        pendingConfirmationEnd = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.confirmationDuration, execute: work)
    }

    private func endConfirmation() {
        pendingConfirmationEnd?.cancel()
        confirmedAt = -.infinity
        if model.confirmation != nil { model.confirmation = nil }
    }

    /// Shows only the bar of this zone. The dots would point at a map that is no longer there.
    private func makeCompact(_ zone: Zone) {
        guard model.compactZone != zone else { return }
        model.setCompactZone(zone)
        panel.setFingers([])
    }

    private func expandLater() {
        guard model.compactZone != nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.model.setCompactZone(nil) }
        pendingExpand = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.expandDelay, execute: work)
    }

    /// Returns whether the finger should feel a click.
    private func perform(_ event: GestureEvent) -> Bool {
        switch event {
        case .began(let zone):
            pendingExpand?.cancel()
            endConfirmation()
            if case .button = zone { model.setCompactZone(nil) }
            model.refreshLevels()
            model.seekDirection = 0
            if model.activeZone != zone { model.activeZone = zone }
            slider = switch zone {
            case .volume: model.volume.map { LevelSlider($0) }
            case .brightness: model.brightness.map { LevelSlider($0) }
            case .seek, .button: nil
            }
        case .slide(.volume, let delta):
            onSlide?()
            makeCompact(.volume)
            guard let move = slider?.move(by: delta), let level = move.newLevel else { return false }
            model.volume = level
            Volume.level = level
            if delta > 0, model.isMuted {
                Volume.isMuted = false
                model.isMuted = false
            }
            return move.reachedLimit
        case .slide(.brightness, let delta):
            onSlide?()
            makeCompact(.brightness)
            guard let move = slider?.move(by: delta), let level = move.newLevel else { return false }
            model.brightness = level
            Brightness.level = level
            return move.reachedLimit
        case .slide:
            break
        case .seek(let direction):
            if model.seekDirection != direction { model.seekDirection = direction }
            makeCompact(.seek)
            // Pressing the arrow keys is the one thing macOS never allows without the permission.
            guard model.canSeek else { return false }
            Keys.pressArrow(right: direction > 0)
            return true
        case .tap(let index):
            let action = model.buttons[index], wasMuted = Volume.isMuted
            action.perform()
            model.isMuted = Volume.isMuted
            if let text = action.confirmation(mutedBefore: wasMuted, mutedNow: model.isMuted) {
                confirm(text, button: index)
            }
        case .ended:
            model.activeZone = nil
            slider = nil
            expandLater()
        }
        return false
    }
}
