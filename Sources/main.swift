import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let settingsKey = "KeyboardShortcut"
    private let tap = KeyboardTap()
    private var sources = InputSources()
    private var statusItem: NSStatusItem?
    private var shortcutWindow: ShortcutWindow?
    private let stateItem = NSMenuItem()
    private let permissionItem = NSMenuItem(
        title: "Enable Global Shortcut…", action: #selector(requestPermission), keyEquivalent: ""
    )
    private let switchItem = NSMenuItem(
        title: "Switch Layout", action: #selector(switchLayout), keyEquivalent: ""
    )
    private let settingsItem = NSMenuItem(
        title: "Set Shortcut…", action: #selector(showSettings), keyEquivalent: ""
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

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "LayoutHop")
        item.button?.toolTip = "LayoutHop"
        item.menu = menu
        statusItem = item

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
        if !tap.isReady && CGPreflightPostEventAccess() { tap.start() }
    }

    @objc private func requestPermission() {
        if CGRequestPostEventAccess() && tap.start() { return }
        let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(settings)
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
            window.onSave = { [weak self] shortcut in
                guard let self else { return }
                self.tap.shortcut = shortcut
                if let data = try? JSONEncoder().encode(shortcut) {
                    UserDefaults.standard.set(data, forKey: self.settingsKey)
                }
            }
            shortcutWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        shortcutWindow?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }
