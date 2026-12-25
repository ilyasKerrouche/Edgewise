import AppKit
import SwiftUI
import TrackpadCore

/// Kept apart from `MapModel` because it changes many times a second during a slide:
/// only the bars and the number observe it, not the whole map.
final class MapLevels: ObservableObject {
    @Published var volume: Double?
    @Published var brightness: Double?
    @Published var isMuted = false

    func fraction(for zone: Zone) -> Double {
        zone == .brightness ? brightness ?? 0 : isMuted ? 0 : volume ?? 0
    }

    func symbol(for zone: Zone) -> String {
        zone == .brightness ? "sun.max.fill" : isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
    }

    func text(for zone: Zone, unavailable: String = L("Unavailable", "Non disponibile")) -> String {
        if zone == .volume, isMuted { return L("Mute", "Muto") }
        return (zone == .brightness ? brightness : volume)
            .map { "\(Int(($0 * 100).rounded()))%" } ?? unavailable
    }
}

enum MapPosition: String, CaseIterable {
    case bottom, center, top

    var title: String {
        switch self {
        case .bottom: L("Bottom", "In basso")
        case .center: L("Center", "Al centro")
        case .top: L("Top", "In alto")
        }
    }

    /// The side the map grows from; the compact bar sits there too.
    fileprivate var anchor: UnitPoint {
        switch self {
        case .bottom: .bottom
        case .center: .center
        case .top: .top
        }
    }

    fileprivate var alignment: Alignment {
        switch self {
        case .bottom: .bottom
        case .center: .center
        case .top: .top
        }
    }

    fileprivate var openingOffset: CGFloat {
        switch self {
        case .bottom: 14
        case .center: 0
        case .top: -14
        }
    }
}

/// What a tapped button just did.
struct Confirmation: Equatable {
    let button: Int
    let text: String
}

final class MapModel: ObservableObject {
    /// Drives the opening and closing movement; `MapPanel` fades the window at the same time.
    @Published var isVisible = false
    @Published private(set) var buttonFaces = ButtonAction.defaults.map(ButtonFace.init)
    var buttons = ButtonAction.defaults {
        didSet { buttonFaces = buttons.map(ButtonFace.init) }
    }
    @Published var activeZone: Zone?
    /// When set, only the bar of this zone shows instead of the whole map.
    @Published private(set) var compactZone: Zone?
    @Published var confirmation: Confirmation?
    @Published var position = MapPosition.bottom
    /// Moving through a video needs the Accessibility permission.
    @Published var canSeek = true
    /// Same as `levels.isMuted`, but published here only when it changes, for the Mute button.
    @Published private(set) var showsMuted = false
    let levels = MapLevels()
    var volume: Double? {
        get { levels.volume }
        set { levels.volume = newValue }
    }
    var brightness: Double? {
        get { levels.brightness }
        set { levels.brightness = newValue }
    }
    var isMuted: Bool {
        get { levels.isMuted }
        set {
            levels.isMuted = newValue
            if showsMuted != newValue { showsMuted = newValue }
        }
    }
    /// -1 back, +1 forward, 0 before the first step.
    @Published var seekDirection = 0

    func setCompactZone(_ zone: Zone?, animated: Bool = true) {
        guard compactZone != zone else { return }
        withAnimation(animated ? .spring(response: 0.3, dampingFraction: 0.85) : nil) { compactZone = zone }
    }

    func refreshLevels() {
        volume = Volume.level
        brightness = Brightness.level
        isMuted = Volume.isMuted
    }
}

/// A small picture of the trackpad showing the zones and the current levels.
/// The fingers are drawn on top by `FingerView`, so that moving one does not redraw all this.
struct MapView: View {
    @ObservedObject var model: MapModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Transparent space around the map, for its shadow and for the opening movement.
    static let margin: CGFloat = 36
    static let size = CGSize(width: 380, height: 250)
    static let accent = Color(red: 1.0, green: 0.72, blue: 0.36)
    private let gap: CGFloat = 6
    static let inset: CGFloat = 12

    var body: some View {
        ZStack(alignment: model.position.alignment) {
            if let zone = model.compactZone {
                CompactView(levels: model.levels, zone: zone, seekDirection: model.seekDirection, canSeek: model.canSeek)
                    .transition(transition)
            } else {
                map.transition(transition)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: model.position.alignment)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .scaleEffect(model.isVisible || reduceMotion ? 1 : 0.9, anchor: model.position.anchor)
        .offset(y: model.isVisible || reduceMotion ? 0 : model.position.openingOffset)
        .padding(Self.margin)
    }

    private var transition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.85, anchor: model.position.anchor).combined(with: .opacity)
    }

    private var map: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            let top = height * ZoneLayout.topHeight
            let bottom = height * ZoneLayout.bottomHeight
            let side = width * ZoneLayout.sideWidth

                VStack(spacing: gap) {
                    HStack(spacing: gap) {
                        ForEach(model.buttonFaces.indices, id: \.self, content: button)
                    }
                    .frame(height: top - gap)

                    HStack(spacing: gap) {
                        LevelBar(levels: model.levels, zone: .brightness, isActive: model.activeZone == .brightness)
                            .frame(width: side - gap)
                        StatusText(levels: model.levels, zone: model.activeZone, confirmation: model.confirmation)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        LevelBar(levels: model.levels, zone: .volume, isActive: model.activeZone == .volume)
                            .frame(width: side - gap)
                    }

                    seekBar.frame(height: bottom - gap)
                }
        }
        .padding(Self.inset)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(white: 0.09).opacity(0.94))
            // On the plain shape only: around the contents it would be blurred again at every change.
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.14)))
        .animation(.easeOut(duration: 0.16), value: model.activeZone)
        .animation(.easeOut(duration: 0.16), value: model.confirmation)
    }

    private func cell(_ isActive: Bool) -> some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(isActive ? Self.accent : Color.white.opacity(0.08))
    }

    private func button(_ index: Int) -> some View {
        let face = model.buttonFaces[index]
        let isActive = model.activeZone == .button(index) || model.confirmation?.button == index
        // Stays marked for as long as the sound is off.
        let isOn = model.showsMuted && model.buttons[index] == .builtIn(.mute)
        return ButtonFaceView(face: face)
        .foregroundStyle(isActive ? Color.black : isOn ? Self.accent : .white)
        .background(cell(isActive))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(Self.accent, lineWidth: isOn && !isActive ? 1.5 : 0))
    }

    private var seekBar: some View {
        let isActive = model.activeZone == .seek
        return HStack {
            Image(systemName: "backward.fill")
            Spacer()
            Image(systemName: "forward.fill")
        }
        .font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity)
        .foregroundStyle(isActive ? Color.black : .white)
        .background(cell(isActive))
    }
}

private struct LevelBar: View {
    @ObservedObject var levels: MapLevels
    let zone: Zone
    let isActive: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.white.opacity(0.08)
            // Scaled rather than resized: it changes the drawing but not the layout.
            (isActive ? MapView.accent : Color.white.opacity(0.24))
                .scaleEffect(y: levels.fraction(for: zone), anchor: .bottom)
            Image(systemName: levels.symbol(for: zone))
                .font(.system(size: 14, weight: .medium))
                .shadow(color: .black.opacity(0.5), radius: 2)
                .frame(width: 30, height: 16)
                .padding(.bottom, 9)
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

/// Middle of the map: what a button just did, or the name and value of the zone being touched.
private struct StatusText: View {
    @ObservedObject var levels: MapLevels
    let zone: Zone?
    let confirmation: Confirmation?

    var body: some View {
        if let confirmation {
            Text(confirmation.text)
                .font(.system(size: 19, weight: .semibold))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .frame(width: 210)
        } else if let zone, let title = title(of: zone) {
            VStack(spacing: 2) {
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.65))
                if zone != .seek {
                    Text(levels.text(for: zone)).font(.system(size: 26, weight: .semibold)).monospacedDigit()
                        // A fixed size, so a new number does not lay out the map again.
                        .frame(width: 210, height: 32)
                }
            }
        } else {
            Color.clear
        }
    }

    private func title(of zone: Zone) -> String? {
        switch zone {
        case .volume: L("Volume", "Volume")
        case .brightness: L("Brightness", "Luminosità")
        case .seek: "Video"
        case .button: nil
        }
    }
}

/// Dots under the fingers. Plain layers: moving one costs almost nothing.
final class FingerView: NSView {
    private var dots: [CALayer] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    /// Positions are 0...1 from the bottom left of the trackpad.
    func show(_ fingers: [CGPoint]) {
        guard !(fingers.isEmpty && dots.allSatisfy(\.isHidden)) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while dots.count < fingers.count {
            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: 24, height: 24)
            dot.cornerRadius = 12
            dot.backgroundColor = CGColor(gray: 1, alpha: 0.35)
            dot.borderColor = CGColor(gray: 1, alpha: 0.8)
            dot.borderWidth = 1.5
            layer?.addSublayer(dot)
            dots.append(dot)
        }
        let area = bounds.insetBy(dx: MapView.margin + MapView.inset, dy: MapView.margin + MapView.inset)
        for (index, dot) in dots.enumerated() {
            dot.isHidden = index >= fingers.count
            guard index < fingers.count else { continue }
            dot.position = CGPoint(x: area.minX + fingers[index].x * area.width,
                                   y: area.minY + fingers[index].y * area.height)
        }
        CATransaction.commit()
    }
}

/// Floating window for the map: never takes focus or clicks, and shows above full-screen apps.
final class MapPanel {
    private let panel: NSPanel
    private let model: MapModel
    private let fingerView = FingerView()
    private var pendingShow: DispatchWorkItem?
    private var pendingClose: DispatchWorkItem?
    private var pendingHide: DispatchWorkItem?

    /// Long enough that a quick right ⌘ shortcut does not flash the map.
    private static let delay = 0.18
    private static let closeDuration = 0.2

    init(model: MapModel) {
        self.model = model
        let size = CGSize(width: MapView.size.width + MapView.margin * 2,
                          height: MapView.size.height + MapView.margin * 2)
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSHostingView(rootView: MapView(model: model))
        panel.contentView = view
        fingerView.frame = view.bounds
        view.addSubview(fingerView)
        // Draw once now, while transparent, so the first opening does not stutter.
        panel.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        panel.orderOut(nil)
    }

    func setFingers(_ fingers: [CGPoint]) {
        // The dots do not take part in the opening and closing animation.
        fingerView.show(model.isVisible && model.compactZone == nil ? fingers : [])
    }

    func show() {
        pendingHide?.cancel()
        pendingHide = nil
        pendingShow?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.open() }
        pendingShow = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    func hide(after delay: Double = 0) {
        pendingShow?.cancel()
        pendingShow = nil
        pendingHide?.cancel()
        pendingHide = nil
        guard model.isVisible else { return }
        guard delay <= 0 else {
            let work = DispatchWorkItem { [weak self] in self?.hide() }
            pendingHide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return
        }

        withAnimation(.easeIn(duration: Self.closeDuration)) { model.isVisible = false }
        fade(to: 0, duration: Self.closeDuration, curve: .easeIn)
        // Remove the window only once the map has faded out.
        let work = DispatchWorkItem { [panel] in panel.orderOut(nil) }
        pendingClose = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDuration + 0.05, execute: work)
    }

    private func open() {
        pendingShow = nil
        pendingClose?.cancel()
        pendingClose = nil

        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main else { return }
        let area = screen.visibleFrame
        let y = switch model.position {
        case .bottom: area.minY + 40 - MapView.margin
        case .center: area.midY - panel.frame.height / 2
        case .top: area.maxY - 24 + MapView.margin - panel.frame.height
        }
        panel.setFrameOrigin(CGPoint(x: screen.frame.midX - panel.frame.width / 2, y: y))
        panel.orderFrontRegardless()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { model.isVisible = true }
        fade(to: 1, duration: 0.18, curve: .easeOut)
    }

    /// Fades the finished window. Fading inside SwiftUI would recompose the whole map at every change.
    private func fade(to alpha: CGFloat, duration: Double, curve: CAMediaTimingFunctionName) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: curve)
            panel.animator().alphaValue = alpha
        }
    }
}
