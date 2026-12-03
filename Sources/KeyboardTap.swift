import AppKit
import IOKit.hidsystem

final class KeyboardTap {
    enum Access {
        case inputMonitoring
        case postEvent

        var options: CGEventTapOptions {
            self == .inputMonitoring ? .listenOnly : .defaultTap
        }

        var isGranted: Bool {
            switch self {
            case .inputMonitoring: return CGPreflightListenEventAccess()
            case .postEvent: return CGPreflightPostEventAccess()
            }
        }

        var menuTitle: String {
            self == .inputMonitoring ? "Enable Input Monitoring…" : "Enable Global Shortcut…"
        }

        var settingsURL: URL {
            let pane = self == .inputMonitoring ? "Privacy_ListenEvent" : "Privacy_Accessibility"
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!
        }

        func request() -> Bool {
            switch self {
            case .inputMonitoring: return CGRequestListenEventAccess()
            case .postEvent: return CGRequestPostEventAccess()
            }
        }
    }

    var shortcut = Shortcut.initial {
        didSet {
            modifierGesture = ModifierGesture()
            if tapAccess == .inputMonitoring && !shortcut.isModifierOnly {
                stop()
            }
        }
    }
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            modifierGesture = ModifierGesture()
            updateTap()
        }
    }
    var onShortcut: (() -> Void)?

    private var port: CFMachPort?
    private var tapAccess: Access?
    private var modifierGesture = ModifierGesture()
    private var swallowedKeys = Set<UInt16>()

    var requiredAccess: Access {
        shortcut.isModifierOnly ? .inputMonitoring : .postEvent
    }

    var isReady: Bool {
        guard let port, CFMachPortIsValid(port) else { return false }
        return isPaused || CGEvent.tapIsEnabled(tap: port)
    }

    @discardableResult
    func start() -> Bool {
        if let port, CFMachPortIsValid(port) {
            updateTap()
            return isReady
        }
        guard let access = authorizedAccess else { return false }
        let events: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown,
            .otherMouseDown, .scrollWheel
        ]
        let mask = events.reduce(CGEventMask(NX_SYSDEFINEDMASK)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: access.options,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let tap = Unmanaged<KeyboardTap>.fromOpaque(context).takeUnretainedValue()
                return tap.handle(type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            return false
        }
        self.port = port
        tapAccess = access
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        updateTap()
        return isReady
    }

    deinit {
        stop()
    }

    private var authorizedAccess: Access? {
        let preferred = requiredAccess
        if preferred.isGranted { return preferred }
        // Keep existing active-filter grants usable for modifier-only shortcuts.
        if preferred == .inputMonitoring && Access.postEvent.isGranted { return .postEvent }
        return nil
    }

    private func stop() {
        if let port { CFMachPortInvalidate(port) }
        port = nil
        tapAccess = nil
    }

    private func updateTap() {
        guard let port, CFMachPortIsValid(port) else { return }
        // Keep receiving the release of any key whose press was suppressed.
        let shouldEnable = !isPaused || !swallowedKeys.isEmpty
        if CGEvent.tapIsEnabled(tap: port) != shouldEnable {
            CGEvent.tapEnable(tap: port, enable: shouldEnable)
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            modifierGesture = ModifierGesture()
            swallowedKeys.removeAll()
            updateTap()
        case .keyDown:
            modifierGesture.interrupt()
            if suppressKeyDown(event) { return nil }
        case .keyUp:
            modifierGesture.interrupt()
            if !swallowedKeys.isEmpty && swallowedKeys.remove(keyCode(of: event)) != nil {
                if isPaused { updateTap() }
                return nil
            }
        case .flagsChanged:
            if !isPaused && shortcut.isModifierOnly &&
                modifierGesture.flagsChanged(code: keyCode(of: event), flags: event.flags) == shortcut {
                trigger()
            }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel:
            modifierGesture.interrupt()
        default:
            if modifierGesture.isTracking && type.rawValue == UInt32(NX_SYSDEFINED),
               let appEvent = NSEvent(cgEvent: event), appEvent.isMediaKeyEvent {
                modifierGesture.interrupt()
            }
        }
        return Unmanaged.passUnretained(event)
    }

    private func suppressKeyDown(_ event: CGEvent) -> Bool {
        // Modifier-only shortcuts never swallow key events.
        guard !swallowedKeys.isEmpty || (!isPaused && !shortcut.isModifierOnly) else { return false }
        let code = keyCode(of: event)
        if swallowedKeys.contains(code) {
            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return true }
            swallowedKeys.remove(code)
            if isPaused { updateTap() }
        }
        guard !isPaused, case let .key(expectedCode, expectedModifiers) = shortcut,
              code == expectedCode, Shortcut.modifiers(in: event.flags) == expectedModifiers,
              event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return false }
        swallowedKeys.insert(code)
        trigger()
        return true
    }

    private func keyCode(of event: CGEvent) -> UInt16 {
        UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
    }

    private func trigger() {
        DispatchQueue.main.async { [weak self] in self?.onShortcut?() }
    }
}

extension NSEvent {
    var isMediaKeyEvent: Bool {
        type == .systemDefined && subtype.rawValue == Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS)
    }
}
