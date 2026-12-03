import Carbon
import CoreGraphics
import IOKit.hidsystem

enum Shortcut: Equatable, Codable {
    case key(code: UInt16, modifiers: UInt64)
    case modifier(code: UInt16)
    case modifierChord(modifiers: UInt64)

    static let initial = Shortcut.modifier(code: UInt16(kVK_Function))

    private static let regularModifiers: CGEventFlags = [
        .maskControl, .maskAlternate, .maskShift, .maskCommand
    ]

    private static let modifierLabels: [(CGEventFlags, String)] = [
        (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘"),
        (.maskSecondaryFn, "Fn/🌐")
    ]

    static func modifiers(in flags: CGEventFlags) -> UInt64 {
        flags.intersection(regularModifiers).rawValue
    }

    var isModifierOnly: Bool {
        if case .key = self { return false }
        return true
    }

    var label: String {
        switch self {
        case let .key(code, modifiers):
            return (Self.labels(for: modifiers) + [keyLabel(code)]).joined(separator: " + ")
        case let .modifier(code):
            return ModifierKey.keys[code]?.label ?? keyLabel(code)
        case let .modifierChord(modifiers):
            return Self.labels(for: modifiers).joined(separator: " + ")
        }
    }

    private static func labels(for modifiers: UInt64) -> [String] {
        let flags = CGEventFlags(rawValue: modifiers)
        return modifierLabels.compactMap { flags.contains($0.0) ? $0.1 : nil }
    }
}

private struct ModifierKey {
    let side: UInt64
    let group: CGEventFlags
    let label: String

    static let keys: [UInt16: ModifierKey] = [
        UInt16(kVK_Control): .init(side: UInt64(NX_DEVICELCTLKEYMASK), group: .maskControl, label: "Left Control"),
        UInt16(kVK_RightControl): .init(side: UInt64(NX_DEVICERCTLKEYMASK), group: .maskControl, label: "Right Control"),
        UInt16(kVK_Option): .init(side: UInt64(NX_DEVICELALTKEYMASK), group: .maskAlternate, label: "Left Option"),
        UInt16(kVK_RightOption): .init(side: UInt64(NX_DEVICERALTKEYMASK), group: .maskAlternate, label: "Right Option"),
        UInt16(kVK_Shift): .init(side: UInt64(NX_DEVICELSHIFTKEYMASK), group: .maskShift, label: "Left Shift"),
        UInt16(kVK_RightShift): .init(side: UInt64(NX_DEVICERSHIFTKEYMASK), group: .maskShift, label: "Right Shift"),
        UInt16(kVK_Command): .init(side: UInt64(NX_DEVICELCMDKEYMASK), group: .maskCommand, label: "Left Command"),
        UInt16(kVK_RightCommand): .init(side: UInt64(NX_DEVICERCMDKEYMASK), group: .maskCommand, label: "Right Command"),
        UInt16(kVK_Function): .init(side: CGEventFlags.maskSecondaryFn.rawValue, group: .maskSecondaryFn, label: "Fn/🌐")
    ]
}

struct ModifierGesture {
    private var candidate: Shortcut?
    private var isReleasing = false
    private var isCancelled = false

    var isTracking: Bool { candidate != nil }

    mutating func interrupt() {
        guard isTracking else { return }
        candidate = nil
        isCancelled = true
    }

    mutating func flagsChanged(code: UInt16, flags: CGEventFlags) -> Shortcut? {
        let modifiers = Self.heldModifiers(in: flags)
        if modifiers == 0 {
            defer { self = ModifierGesture() }
            switch candidate {
            case .modifier(let expected) where code == expected:
                return candidate
            case .modifierChord(let expected):
                guard let key = ModifierKey.keys[code], expected & key.group.rawValue != 0 else {
                    return nil
                }
                return candidate
            default:
                return nil
            }
        }
        guard !isCancelled else { return nil }
        guard let key = ModifierKey.keys[code] else {
            candidate = nil
            isCancelled = true
            return nil
        }
        guard flags.rawValue & key.side != 0 else {
            isReleasing = true
            return nil
        }

        // A modifier-only shortcut fires after all its keys have been released.
        // Any key press during release starts a different gesture.
        if isReleasing {
            interrupt()
        } else if candidate == nil && modifiers == key.group.rawValue {
            candidate = .modifier(code: code)
        } else if candidate != nil && modifiers.nonzeroBitCount > 1 {
            candidate = .modifierChord(modifiers: modifiers)
        } else {
            interrupt()
        }
        return nil
    }

    private static func heldModifiers(in flags: CGEventFlags) -> UInt64 {
        // macOS can also set the Fn flag on navigation and function key events.
        Shortcut.modifiers(in: flags) | flags.intersection(.maskSecondaryFn).rawValue
    }
}

private let specialKeyLabels: [UInt16: String] = [
    UInt16(kVK_Return): "Return", UInt16(kVK_Tab): "Tab", UInt16(kVK_Space): "Space",
    UInt16(kVK_Delete): "Backspace", UInt16(kVK_ForwardDelete): "Delete",
    UInt16(kVK_Escape): "Esc", UInt16(kVK_Home): "Home", UInt16(kVK_End): "End",
    UInt16(kVK_PageUp): "Page Up", UInt16(kVK_PageDown): "Page Down",
    UInt16(kVK_LeftArrow): "←", UInt16(kVK_RightArrow): "→",
    UInt16(kVK_UpArrow): "↑", UInt16(kVK_DownArrow): "↓",
    UInt16(kVK_ANSI_KeypadEnter): "Enter (Num)", UInt16(kVK_ANSI_KeypadClear): "Clear",
    UInt16(kVK_F1): "F1", UInt16(kVK_F2): "F2", UInt16(kVK_F3): "F3",
    UInt16(kVK_F4): "F4", UInt16(kVK_F5): "F5", UInt16(kVK_F6): "F6",
    UInt16(kVK_F7): "F7", UInt16(kVK_F8): "F8", UInt16(kVK_F9): "F9",
    UInt16(kVK_F10): "F10", UInt16(kVK_F11): "F11", UInt16(kVK_F12): "F12",
    UInt16(kVK_F13): "F13", UInt16(kVK_F14): "F14", UInt16(kVK_F15): "F15",
    UInt16(kVK_F16): "F16", UInt16(kVK_F17): "F17", UInt16(kVK_F18): "F18",
    UInt16(kVK_F19): "F19", UInt16(kVK_F20): "F20"
]

private func keyLabel(_ code: UInt16) -> String {
    if let label = specialKeyLabels[code] { return label }
    guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
          let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
        return "Key \(code)"
    }
    let layout = Unmanaged<CFData>.fromOpaque(data).takeUnretainedValue()
    guard let bytes = CFDataGetBytePtr(layout) else { return "Key \(code)" }
    let keyboard = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
    var deadKeyState: UInt32 = 0
    var length = 0
    var buffer = [UniChar](repeating: 0, count: 8)
    let status = UCKeyTranslate(
        keyboard, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
        OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, buffer.count, &length, &buffer
    )
    guard status == noErr, length > 0 else { return "Key \(code)" }
    return String(decoding: buffer.prefix(length), as: UTF16.self).uppercased()
}
