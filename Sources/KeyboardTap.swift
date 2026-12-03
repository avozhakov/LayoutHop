import AppKit
import IOKit.hidsystem

final class KeyboardTap {
    var shortcut = Shortcut.initial {
        didSet { modifierGesture = ModifierGesture() }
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
    private var modifierGesture = ModifierGesture()
    private var swallowedKeys = Set<UInt16>()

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
        let events: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown,
            .otherMouseDown, .scrollWheel
        ]
        let mask = events.reduce(CGEventMask(NX_SYSDEFINEDMASK)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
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
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        updateTap()
        return isReady
    }

    deinit {
        if let port { CFMachPortInvalidate(port) }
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
