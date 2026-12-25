import AppKit
import SwiftUI
import TrackpadCore

extension ButtonAction {
    var title: String {
        switch self {
        case .app(let path):
            let name = FileManager.default.displayName(atPath: path)
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        case .builtIn(let action):
            switch action {
            case .notes: return L("Notes", "Note")
            case .screenshot: return L("Screenshot", "Schermata")
            case .showDesktop: return L("Desktop", "Scrivania")
            case .missionControl: return "Mission Control"
            case .playPause: return L("Play/Pause", "Play/Pausa")
            case .previousTrack: return L("Previous", "Precedente")
            case .nextTrack: return L("Next", "Successivo")
            case .mute: return L("Mute", "Muto")
            case .nothing: return L("Nothing", "Nessuna azione")
            }
        }
    }

    /// What to tell the user after a tap, or nil when there is nothing to say.
    /// The mute button reports the state that results, read after `perform()`.
    func confirmation(mutedBefore: Bool, mutedNow: Bool) -> String? {
        switch self {
        case .app: L("Opening \(title)", "Apro \(title)")
        case .builtIn(.notes): L("Opening Notes", "Apro Note")
        case .builtIn(.mute):
            mutedBefore == mutedNow ? L("Mute unavailable", "Muto non disponibile")
                : mutedNow ? L("Sound off", "Muto attivato") : L("Sound on", "Audio riattivato")
        case .builtIn(.nothing): nil
        case .builtIn: title
        }
    }

    func perform() {
        switch self {
        case .app(let path): Self.open(path)
        case .builtIn(let action):
            switch action {
            case .notes: Self.open("/System/Applications/Notes.app")
            case .screenshot: Self.open("/System/Applications/Utilities/Screenshot.app")
            case .showDesktop: Self.notifyDock("com.apple.showdesktop.awake")
            case .missionControl: Self.notifyDock("com.apple.expose.awake")
            case .playPause: Keys.pressMedia(.playPause)
            case .previousTrack: Keys.pressMedia(.previous)
            case .nextTrack: Keys.pressMedia(.next)
            case .mute: Volume.isMuted.toggle()
            case .nothing: break
            }
        }
    }

    private static func open(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, error in
            // Typically the app was moved or deleted.
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }

    private static func notifyDock(_ name: String) {
        typealias Notify = @convention(c) (CFString, Int32) -> Void
        systemFunction("CoreDockSendNotification",
                       in: "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices",
                       as: Notify.self)?(name as CFString, 0)
    }
}

/// A button ready to draw. Built once per change, since the map redraws on every finger movement.
struct ButtonFace {
    let title: String
    let image: NSImage?
    let isAppIcon: Bool

    init(_ action: ButtonAction) {
        switch action {
        case .app(let path):
            title = action.title
            image = NSWorkspace.shared.icon(forFile: path)
            isAppIcon = true
        case .builtIn(let builtIn):
            title = builtIn == .nothing ? "" : action.title
            let symbol: String? = switch builtIn {
            case .notes: "note.text"
            case .screenshot: "camera.viewfinder"
            case .showDesktop: "macwindow"
            case .missionControl: "rectangle.3.group"
            case .playPause: "playpause.fill"
            case .previousTrack: "backward.end.fill"
            case .nextTrack: "forward.end.fill"
            case .mute: "speaker.slash.fill"
            case .nothing: nil
            }
            image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            isAppIcon = false
        }
    }
}

/// Icon and name, filling the space it is given.
struct ButtonFaceView: View {
    let face: ButtonFace

    var body: some View {
        VStack(spacing: 4) {
            if let image = face.image {
                if face.isAppIcon {
                    Image(nsImage: image).resizable().frame(width: 20, height: 20).frame(height: 16)
                } else {
                    Image(nsImage: image).renderingMode(.template)
                        .font(.system(size: 14, weight: .medium)).frame(height: 16)
                }
            }
            Text(face.title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension SlideSpeed {
    var title: String {
        switch self {
        case .slow: L("Slow", "Lenta")
        case .normal: L("Normal", "Normale")
        case .fast: L("Fast", "Veloce")
        }
    }
}
