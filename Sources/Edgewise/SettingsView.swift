import AppKit
import ServiceManagement
import SwiftUI
import TrackpadCore
import UniformTypeIdentifiers

/// What the windows need to know about the running app.
final class AppStatus: ObservableObject {
    @Published var isRunning = false
    /// The Accessibility permission. Without it everything works except moving through videos.
    @Published var hasPermission = false
    /// Progress through the welcome steps.
    @Published var hasHeldKey = false
    @Published var hasSlid = false
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var status: AppStatus
    let allow: () -> Void
    let openWelcome: () -> Void

    @State private var selectedButton = 0
    @State private var opensAtLogin = false
    @State private var loginError: String?

    static let width: CGFloat = 500

    var body: some View {
        Form {
            if settings.isEnabled && !status.hasPermission {
                Section { permissionNotice }
            }

            Section {
                TrackpadPicture(buttons: settings.buttons, selection: $selectedButton)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                buttonRow
            } header: {
                Text(L("Top buttons", "Pulsanti in alto"))
            } footer: {
                HStack {
                    Text(L("Click a button on the trackpad to change it.",
                           "Clicca un pulsante sul trackpad per cambiarlo."))
                    Spacer()
                    Button(L("Restore defaults", "Ripristina predefiniti")) { settings.buttons = ButtonAction.defaults }
                        .disabled(settings.buttons == ButtonAction.defaults)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            Section(L("Gestures", "Gesti")) {
                Picker(L("Hold key", "Tasto da tenere premuto"), selection: $settings.holdKey) {
                    ForEach(HoldKey.allCases, id: \.self) { Text($0.title) }
                }
                Picker(L("Slide speed", "Velocità di scorrimento"), selection: $settings.speed) {
                    ForEach(SlideSpeed.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented)
                Toggle(L("Trackpad vibration", "Vibrazione del trackpad"), isOn: $settings.vibrates)
            }

            Section(L("On-screen map", "Mappa sullo schermo")) {
                Toggle(L("Show while holding the key", "Mostra mentre tieni premuto il tasto"), isOn: $settings.showsMap)
                Picker(L("Position", "Posizione"), selection: $settings.mapPosition) {
                    ForEach(MapPosition.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented)
                .disabled(!settings.showsMap)
            }

            Section(L("General", "Generale")) {
                Toggle(L("Open at login", "Apri al login"), isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
                LabeledContent(L("Welcome guide", "Guida di benvenuto")) {
                    Button(L("Show", "Mostra"), action: openWelcome)
                }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: Self.width)
        .onAppear { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private var permissionNotice: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.fill").font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Unlock the video zone", "Sblocca la zona video")).fontWeight(.medium)
                Text(L("Moving through videos needs the Accessibility permission. Everything else works without it.",
                       "Per muoverti nei video serve il permesso Accessibilità. Tutto il resto funziona anche senza."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button(L("Allow…", "Consenti…"), action: allow)
        }
    }

    private var buttonRow: some View {
        HStack {
            Picker(L("Button \(selectedButton + 1)", "Pulsante \(selectedButton + 1)"),
                   selection: $settings.buttons[selectedButton]) {
                ForEach(ButtonAction.BuiltIn.allCases.filter { $0 != .nothing }, id: \.self) {
                    Text(ButtonAction.builtIn($0).title).tag(ButtonAction.builtIn($0))
                }
                Divider()
                if case .app = settings.buttons[selectedButton] {
                    Text(settings.buttons[selectedButton].title).tag(settings.buttons[selectedButton])
                }
                Text(ButtonAction.builtIn(.nothing).title).tag(ButtonAction.builtIn(.nothing))
            }
            Button(L("Choose app…", "Scegli app…"), action: chooseApp)
        }
    }

    private func chooseApp() {
        let button = selectedButton
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = L("Choose the app for button \(button + 1)", "Scegli l'app per il pulsante \(button + 1)")
        let finish = { (response: NSApplication.ModalResponse) in
            if response == .OK, let url = panel.url { settings.buttons[button] = .app(url.path) }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    private func setOpensAtLogin(_ newValue: Bool) {
        do {
            if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// The trackpad with its zones. The top buttons can be clicked; the edges show what they do.
struct TrackpadPicture: View {
    let buttons: [ButtonAction]
    /// The button being edited; nil makes the picture a plain illustration.
    var selection: Binding<Int>?
    var highlightsVolume = false

    private let gap: CGFloat = 6

    var body: some View {
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                ForEach(buttons.indices, id: \.self, content: button)
            }
            .frame(height: 50)
            HStack(spacing: gap) {
                edge("sun.max.fill", L("Brightness", "Luminosità")).frame(width: 72)
                Color.clear
                edge("speaker.wave.2.fill", L("Volume", "Volume"), isHighlighted: highlightsVolume).frame(width: 72)
            }
            HStack {
                Image(systemName: "backward.fill")
                Spacer()
                Text("Video").font(.system(size: 10, weight: .medium))
                Spacer()
                Image(systemName: "forward.fill")
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(.white.opacity(0.55))
            .background(shape.fill(.white.opacity(0.05)))
        }
        .padding(12)
        .frame(width: 400, height: 236)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(white: 0.11)))
        .foregroundStyle(.white)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 11, style: .continuous) }

    private func edge(_ symbol: String, _ title: String, isHighlighted: Bool = false) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
            Text(title).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(isHighlighted ? Color.black : .white.opacity(0.55))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(isHighlighted ? MapView.accent : .white.opacity(0.05)))
        .accessibilityElement(children: .combine)
    }

    private func button(_ index: Int) -> some View {
        let isSelected = index == selection?.wrappedValue
        return Button { selection?.wrappedValue = index } label: {
            ButtonFaceView(face: ButtonFace(buttons[index]))
                .foregroundStyle(isSelected ? Color.black : .white)
                .background(shape.fill(isSelected ? MapView.accent : .white.opacity(0.13)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(selection != nil)
        .accessibilityLabel(L("Button \(index + 1): \(buttons[index].title)", "Pulsante \(index + 1): \(buttons[index].title)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
