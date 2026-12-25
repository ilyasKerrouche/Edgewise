import SwiftUI
import TrackpadCore

/// First-run guide: try the two basic gestures, then unlock the video zone if wanted. Each step ticks itself off.
struct WelcomeView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var status: AppStatus
    let allow: () -> Void
    let openSettings: () -> Void
    let finish: () -> Void

    private var isDone: Bool { status.hasHeldKey && status.hasSlid }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 76, height: 76)
                Text(L("Welcome to Edgewise", "Benvenuto in Edgewise"))
                    .font(.system(size: 24, weight: .bold))
                Text(L("Hold one key and the trackpad controls your Mac.",
                       "Tieni premuto un tasto e il trackpad controlla il Mac."))
                    .foregroundStyle(.secondary)
            }

            TrackpadPicture(buttons: settings.buttons, highlightsVolume: status.hasHeldKey && !status.hasSlid)

            VStack(spacing: 0) {
                step(1, isDone: status.hasHeldKey, isCurrent: !status.hasHeldKey,
                     title: L("Hold \(settings.holdKey.title)", "Tieni premuto \(settings.holdKey.title)"),
                     detail: L("A map of the trackpad appears on screen.", "Sullo schermo appare la mappa del trackpad.")) {}
                Divider().padding(.leading, 50)
                step(2, isDone: status.hasSlid, isCurrent: status.hasHeldKey && !status.hasSlid,
                     title: L("Slide along the right edge", "Scorri sul bordo destro"),
                     detail: L("Keep holding the key: the volume follows your finger. Slowly for fine steps.",
                               "Continua a tenere premuto il tasto: il volume segue il dito. Piano per essere preciso.")) {}
                Divider().padding(.leading, 50)
                step(3, isDone: status.hasPermission, isCurrent: isDone && !status.hasPermission,
                     title: L("Optional: unlock the video zone", "Facoltativo: sblocca la zona video"),
                     detail: L("Moving through videos needs the Accessibility permission. The app does not record what you type or use the internet.",
                               "Per muoverti nei video serve il permesso Accessibilità. L'app non registra ciò che scrivi e non usa internet.")) {
                    if !status.hasPermission { Button(L("Allow…", "Consenti…"), action: allow) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.quaternary.opacity(0.5)))
            .animation(.easeOut(duration: 0.2), value: status.hasPermission)
            .animation(.easeOut(duration: 0.2), value: status.hasHeldKey)
            .animation(.easeOut(duration: 0.2), value: status.hasSlid)

            HStack {
                Button(L("Settings…", "Impostazioni…"), action: openSettings)
                Spacer()
                Button(isDone ? L("Done", "Fine") : L("Skip", "Salta"), action: finish)
                    .keyboardShortcut(isDone ? .defaultAction : .cancelAction)
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 24)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func step<Accessory: View>(_ number: Int, isDone: Bool, isCurrent: Bool, title: String, detail: String,
                                       @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(isDone ? Color.green : isCurrent ? MapView.accent : .secondary.opacity(0.25))
                if isDone {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isCurrent ? Color.black : .secondary)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
        }
        .padding(12)
        .accessibilityElement(children: .contain)
        .accessibilityValue(isDone ? L("Done", "Completato") : "")
    }
}
