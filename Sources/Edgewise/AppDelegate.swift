import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings()
    private let status = AppStatus()
    private let controller = Controller()
    private let settingsWindow = AppWindow(title: "Edgewise", maximumHeight: 860)
    private let welcomeWindow = AppWindow(title: L("Welcome", "Benvenuto"))
    private var hasAskedPermission = false
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        NSApp.mainMenu = makeMainMenu()

        // Trackpads stop reporting after sleep until they are reconnected.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        // Sent when any app gains or loses the Accessibility permission.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(permissionMayHaveChanged),
            name: Notification.Name("com.apple.accessibility.api"), object: nil)

        settings.onChange = { [weak self] in self?.applySettings() }
        // Slides report many times a second: publish only the first one.
        controller.onHold = { [status] in if !status.hasHeldKey { status.hasHeldKey = true } }
        controller.onSlide = { [status] in if !status.hasSlid { status.hasSlid = true } }
        welcomeWindow.onClose = { [settings] in settings.hasSeenWelcome = true }

        applySettings()
        if !settings.hasSeenWelcome { openWelcome() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }

    /// Opening the app again from Finder shows the settings: useful if the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    private func applySettings() {
        controller.apply(settings)
        if settings.isEnabled, !status.isRunning {
            start()
        } else if !settings.isEnabled, status.isRunning {
            stop()
        }
        updateIcon()
    }

    private func start() {
        status.hasPermission = controller.start()
        status.isRunning = true
        // A safety net for the notification above, which macOS does not document.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.checkPermission() }
        permissionTimer?.tolerance = 1
    }

    private func stop() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        controller.stop()
        status.isRunning = false
        status.hasPermission = false
    }

    @objc private func permissionMayHaveChanged() {
        // The new state is not readable until a moment after the notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.checkPermission() }
    }

    /// Moves between full and permission-free operation without a restart.
    private func checkPermission() {
        let isTrusted = AXIsProcessTrusted()
        guard status.isRunning, isTrusted != status.hasPermission else { return }
        if !isTrusted { controller.stop() }
        status.hasPermission = controller.start()
        // The user is coming back from System Settings to go on with the guide.
        if status.hasPermission, welcomeWindow.isVisible { welcomeWindow.bringToFront() }
    }

    private func updateIcon() {
        if statusItem.button?.image == nil {
            let image = NSImage(systemSymbolName: "rectangle.and.hand.point.up.left.filled",
                                accessibilityDescription: "Edgewise")
            image?.isTemplate = true
            statusItem.button?.image = image
        }
        statusItem.button?.appearsDisabled = !status.isRunning
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if status.isRunning && !status.hasPermission {
            add(to: menu, L("Unlock the video zone…", "Sblocca la zona video…"), #selector(askPermission))
            menu.addItem(.separator())
        }
        add(to: menu, L("Enabled", "Attiva"), #selector(toggleEnabled)).state = settings.isEnabled ? .on : .off
        add(to: menu, L("Settings…", "Impostazioni…"), #selector(openSettings), key: ",")
        menu.addItem(.separator())
        add(to: menu, L("Quit Edgewise", "Esci da Edgewise"), #selector(quit), key: "q")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    /// Never visible, since the app has no Dock icon, but it makes ⌘W close the settings window.
    private func makeMainMenu() -> NSMenu {
        let file = NSMenu(title: "File")
        file.addItem(withTitle: L("Close", "Chiudi"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let item = NSMenuItem()
        item.submenu = file
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(item)
        return main
    }

    @objc private func toggleEnabled() {
        settings.isEnabled.toggle()
    }

    @objc private func openSettings() {
        settingsWindow.show {
            SettingsView(settings: settings, status: status,
                         allow: { [weak self] in self?.askPermission() },
                         openWelcome: { [weak self] in self?.openWelcome() })
        }
    }

    private func openWelcome() {
        settings.isEnabled = true
        status.hasHeldKey = false
        status.hasSlid = false
        welcomeWindow.show {
            WelcomeView(settings: settings, status: status,
                        allow: { [weak self] in self?.askPermission() },
                        openSettings: { [weak self] in self?.openSettings() },
                        finish: { [weak self] in self?.welcomeWindow.close() })
        }
    }

    /// The first time, macOS shows its own request, which also adds the app to the Accessibility list.
    /// After that, go straight to the list.
    @objc private func askPermission() {
        guard hasAskedPermission else {
            hasAskedPermission = true
            let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(prompt)
            return
        }
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func didWake() {
        if status.isRunning { TrackpadReader.shared.restart() }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
