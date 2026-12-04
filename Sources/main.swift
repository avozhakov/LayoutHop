import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let settingsKey = "KeyboardShortcut"
    private let tap = KeyboardTap()
    private var sources = InputSources()
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?
    private var shortcutWindow: ShortcutWindow?
    private let stateItem = NSMenuItem()
    private let permissionItem = NSMenuItem(
        title: "Enable Global Shortcut…", action: #selector(requestPermission), keyEquivalent: ""
    )
    private let switchItem = NSMenuItem(
        title: "Switch Layout", action: #selector(switchLayout), keyEquivalent: ""
    )
    private let settingsItem = NSMenuItem(
        title: "Settings…", action: #selector(showSettings), keyEquivalent: ""
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            tap.shortcut = saved
        }
        tap.onShortcut = { [weak self] in
            self?.switchLayout()
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        for item in [permissionItem, switchItem, settingsItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "Quit LayoutHop", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""
        )
        quitItem.target = NSApp
        menu.addItem(quitItem)

        // macOS decides whether the icon is shown: System Settings → Menu Bar.
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "LayoutHop")
        statusItem.button?.toolTip = "LayoutHop"
        statusItem.menu = menu

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(reloadSources),
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil
        )
        reloadSources()
        startIfAuthorized()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        startIfAuthorized()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func menuWillOpen(_ menu: NSMenu) {
        if !sources.canSwitch { reloadSources() }
        startIfAuthorized()
        if !sources.canSwitch {
            stateItem.title = "Add a second input source in System Settings"
        } else if !tap.isReady {
            stateItem.title = "Global shortcut is disabled"
        } else {
            stateItem.title = "Shortcut: \(tap.shortcut.label)"
        }
        switchItem.isEnabled = sources.canSwitch
        permissionItem.title = tap.requiredAccess.menuTitle
        permissionItem.isHidden = tap.isReady
    }

    func windowDidBecomeKey(_ notification: Notification) {
        updatePause()
    }

    func windowDidResignKey(_ notification: Notification) {
        updatePause()
    }

    func windowWillClose(_ notification: Notification) {
        shortcutWindow = nil
        updatePause()
    }

    private func startIfAuthorized() {
        if !tap.isReady { tap.start() }
        let isReady = tap.isReady
        shortcutWindow?.updatePermissionButton(title: isReady ? nil : tap.requiredAccess.menuTitle)
        watchForPermission(!isReady)
    }

    /// macOS does not notify the app when access is granted, and with the menu bar icon hidden
    /// nothing else would retry. Check every few seconds, and only while the shortcut is not working.
    private func watchForPermission(_ enabled: Bool) {
        guard enabled != (permissionTimer != nil) else { return }
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard enabled else { return }
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            self?.startIfAuthorized()
        }
        timer.tolerance = 1.5
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    @objc private func requestPermission() {
        let access = tap.requiredAccess
        if access.request() {
            startIfAuthorized()
            if tap.isReady { return }
        }
        NSWorkspace.shared.open(access.settingsURL)
    }

    @objc private func reloadSources() {
        sources.reload()
        updatePause()
    }

    private func updatePause() {
        tap.isPaused = !sources.canSwitch || shortcutWindow?.isKeyWindow == true
    }

    @objc private func switchLayout() {
        guard sources.canSwitch, !sources.selectNext() else { return }
        reloadSources()
        sources.selectNext()
    }

    @objc private func showSettings() {
        if shortcutWindow == nil {
            let window = ShortcutWindow(shortcut: tap.shortcut)
            window.delegate = self
            window.onPermissionRequest = { [weak self] in
                self?.requestPermission()
            }
            window.onSave = { [weak self] shortcut in
                guard let self else { return }
                self.tap.shortcut = shortcut
                if let data = try? JSONEncoder().encode(shortcut) {
                    UserDefaults.standard.set(data, forKey: self.settingsKey)
                }
                self.startIfAuthorized()
            }
            shortcutWindow = window
        }
        startIfAuthorized()
        NSApp.activate(ignoringOtherApps: true)
        shortcutWindow?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }
