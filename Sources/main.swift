import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let settingsKey = "KeyboardShortcut"
    private let iconVisibilityKey = "ShowMenuBarIcon"
    private let tap = KeyboardTap()
    private let statusMenu = NSMenu()
    private var sources = InputSources()
    private var statusItem: NSStatusItem?
    private var statusVisibilityObservation: NSKeyValueObservation?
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
    private let hideIconItem = NSMenuItem(
        title: "Hide Menu Bar Icon", action: #selector(hideMenuBarIcon), keyEquivalent: ""
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            tap.shortcut = saved
        }
        tap.onShortcut = { [weak self] in
            self?.switchLayout()
        }

        let menu = statusMenu
        menu.delegate = self
        menu.autoenablesItems = false
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        for item in [permissionItem, switchItem, settingsItem, hideIconItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "Quit LayoutHop", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""
        )
        quitItem.target = NSApp
        menu.addItem(quitItem)

        if UserDefaults.standard.object(forKey: iconVisibilityKey) as? Bool != false {
            installMenuBarIcon()
        }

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
        shortcutWindow?.updatePermissionButton(title: tap.isReady ? nil : tap.requiredAccess.menuTitle)
    }

    @objc private func requestPermission() {
        let access = tap.requiredAccess
        if access.request() {
            startIfAuthorized()
            if tap.isReady { return }
        }
        NSWorkspace.shared.open(access.settingsURL)
    }

    private func saveMenuBarVisibility(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: iconVisibilityKey)
        shortcutWindow?.updateMenuBarVisibility(visible)
    }

    private func installMenuBarIcon() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "LayoutHopMenuBarIcon"
        item.behavior = [.removalAllowed]
        item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "LayoutHop")
        item.button?.toolTip = "LayoutHop"
        item.menu = statusMenu
        statusItem = item
        statusVisibilityObservation = item.observe(\.isVisible, options: [.new]) { [weak self] item, _ in
            self?.saveMenuBarVisibility(item.isVisible)
        }
    }

    private func setMenuBarVisibility(_ visible: Bool) {
        if visible {
            if statusItem == nil { installMenuBarIcon() }
            statusItem?.isVisible = true
        } else if let item = statusItem {
            statusVisibilityObservation = nil
            statusItem = nil
            NSStatusBar.system.removeStatusItem(item)
        }
        saveMenuBarVisibility(visible)
    }

    @objc private func hideMenuBarIcon() {
        setMenuBarVisibility(false)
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
            window.updateMenuBarVisibility(statusItem?.isVisible ?? false)
            window.onMenuBarVisibilityChange = { [weak self] visible in
                self?.setMenuBarVisibility(visible)
            }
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
