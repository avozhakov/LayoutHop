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
            resetGesture()
            // Modifier-only and ordinary shortcuts use different event masks and permissions.
            if shortcut.isModifierOnly != oldValue.isModifierOnly { stop() }
        }
    }
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            resetGesture()
            updateTap()
        }
    }
    var onShortcut: (() -> Void)?

    /// Receives only the events the shortcut itself needs:
    /// `flagsChanged` for a modifier-only shortcut, `keyDown`/`keyUp` for an ordinary one.
    private var port: CFMachPort?
    /// Modifier-only shortcuts: receives the events that cancel a modifier tap
    /// (keys, clicks, scrolling, media keys). It is enabled only while a modifier is held,
    /// so typing, clicking and scrolling do not wake the app the rest of the time.
    private var interruptPort: CFMachPort?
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
        stop()
        guard let access = authorizedAccess else { return false }
        if shortcut.isModifierOnly {
            port = makeTap([.flagsChanged], access)
            interruptPort = makeTap(
                [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel],
                access, extraMask: CGEventMask(NX_SYSDEFINEDMASK)
            )
            if let interruptPort {
                CGEvent.tapEnable(tap: interruptPort, enable: false)
            } else {
                stop()
            }
        } else {
            port = makeTap([.keyDown, .keyUp], access)
        }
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

    private func makeTap(
        _ events: [CGEventType], _ access: Access, extraMask: CGEventMask = 0
    ) -> CFMachPort? {
        let mask = events.reduce(extraMask) { $0 | (1 << $1.rawValue) }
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
        ) else { return nil }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return port
    }

    private func stop() {
        // Invalidating a port also removes its run loop source.
        for port in [port, interruptPort] {
            if let port { CFMachPortInvalidate(port) }
        }
        port = nil
        interruptPort = nil
        modifierGesture = ModifierGesture()
        swallowedKeys.removeAll()
    }

    private func updateTap() {
        guard let port, CFMachPortIsValid(port) else { return }
        // Keep receiving the release of any key whose press was suppressed.
        let shouldEnable = !isPaused || !swallowedKeys.isEmpty
        if CGEvent.tapIsEnabled(tap: port) != shouldEnable {
            CGEvent.tapEnable(tap: port, enable: shouldEnable)
        }
        updateInterruptTap()
    }

    private func updateInterruptTap() {
        guard let interruptPort, CFMachPortIsValid(interruptPort) else { return }
        let shouldEnable = !isPaused && modifierGesture.isTracking
        if CGEvent.tapIsEnabled(tap: interruptPort) != shouldEnable {
            CGEvent.tapEnable(tap: interruptPort, enable: shouldEnable)
        }
    }

    private func resetGesture() {
        modifierGesture = ModifierGesture()
        updateInterruptTap()
    }

    /// The interrupt tap and the main tap deliver events independently, so an event generated right after
    /// the modifiers are released can arrive before that release. macOS does this on every Fn tap:
    /// it sends a Globe key press (key code 179) at the moment Fn is released.
    /// Only an event made while a modifier was still held cancels the gesture.
    private func interruptGesture(by event: CGEvent) {
        guard modifierGesture.isTracking, ModifierGesture.heldModifiers(in: event.flags) != 0 else { return }
        modifierGesture.interrupt()
        updateInterruptTap()
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            modifierGesture = ModifierGesture()
            swallowedKeys.removeAll()
            updateTap()
        case .flagsChanged:
            if !isPaused && shortcut.isModifierOnly &&
                modifierGesture.flagsChanged(code: keyCode(of: event), flags: event.flags) == shortcut {
                trigger()
            }
            updateInterruptTap()
        case .keyDown:
            if shortcut.isModifierOnly {
                interruptGesture(by: event)
            } else if suppressKeyDown(event) {
                return nil
            }
        case .keyUp:
            if shortcut.isModifierOnly {
                interruptGesture(by: event)
            } else if !swallowedKeys.isEmpty && swallowedKeys.remove(keyCode(of: event)) != nil {
                if isPaused { updateTap() }
                return nil
            }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            interruptGesture(by: event)
        case .scrollWheel:
            // Momentum scrolling continues after the fingers leave the trackpad: it is not a new action.
            if event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 { interruptGesture(by: event) }
        default:
            if modifierGesture.isTracking && type.rawValue == UInt32(NX_SYSDEFINED),
               let appEvent = NSEvent(cgEvent: event), appEvent.isMediaKeyEvent {
                interruptGesture(by: event)
            }
        }
        return Unmanaged.passUnretained(event)
    }

    private func suppressKeyDown(_ event: CGEvent) -> Bool {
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
