import AppKit
import Carbon

final class ShortcutWindow: NSWindow {
    var onSave: ((Shortcut) -> Void)?
    var onMenuBarVisibilityChange: ((Bool) -> Void)?
    var onPermissionRequest: (() -> Void)?

    private var shortcut: Shortcut
    private var gesture = ModifierGesture()
    private var isRecording = false
    private let shortcutLabel = NSTextField(labelWithString: "")
    private let instructions = NSTextField(wrappingLabelWithString: "")
    private lazy var recordButton = NSButton(
        title: "Record", target: self, action: #selector(toggleRecording)
    )
    private lazy var menuBarCheckbox = NSButton(
        checkboxWithTitle: "Show Menu Bar Icon", target: self, action: #selector(toggleMenuBarIcon)
    )
    private lazy var permissionButton = NSButton(
        title: "Enable Global Shortcut…", target: self, action: #selector(requestPermission)
    )

    init(shortcut: Shortcut) {
        self.shortcut = shortcut
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 230),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        title = "LayoutHop"
        isReleasedWhenClosed = false
        center()

        let titleLabel = NSTextField(labelWithString: "Layout shortcut")
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        shortcutLabel.font = .systemFont(ofSize: 23, weight: .medium)
        shortcutLabel.lineBreakMode = .byTruncatingTail
        instructions.textColor = .secondaryLabelColor
        instructions.font = .systemFont(ofSize: 13)
        recordButton.bezelStyle = .rounded
        permissionButton.bezelStyle = .rounded

        let content = NSView()
        contentView = content
        for view in [titleLabel, shortcutLabel, instructions, menuBarCheckbox, permissionButton, recordButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            shortcutLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            shortcutLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            shortcutLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            instructions.topAnchor.constraint(equalTo: shortcutLabel.bottomAnchor, constant: 10),
            instructions.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            instructions.trailingAnchor.constraint(equalTo: shortcutLabel.trailingAnchor),
            menuBarCheckbox.topAnchor.constraint(equalTo: instructions.bottomAnchor, constant: 16),
            menuBarCheckbox.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            recordButton.trailingAnchor.constraint(equalTo: shortcutLabel.trailingAnchor),
            recordButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18),
            recordButton.topAnchor.constraint(greaterThanOrEqualTo: menuBarCheckbox.bottomAnchor, constant: 8),
            permissionButton.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            permissionButton.trailingAnchor.constraint(lessThanOrEqualTo: recordButton.leadingAnchor, constant: -8),
            permissionButton.centerYAnchor.constraint(equalTo: recordButton.centerYAnchor)
        ])
        updateLabels()
    }

    func updateMenuBarVisibility(_ visible: Bool) {
        menuBarCheckbox.state = visible ? .on : .off
    }

    func updatePermissionButton(title: String?) {
        permissionButton.isHidden = title == nil
        if let title { permissionButton.title = title }
    }

    @objc private func toggleMenuBarIcon() {
        onMenuBarVisibilityChange?(menuBarCheckbox.state == .on)
    }

    @objc private func requestPermission() {
        onPermissionRequest?()
    }

    @objc private func toggleRecording() {
        gesture = ModifierGesture()
        isRecording.toggle()
        updateLabels()
    }

    override func resignKey() {
        if isRecording { toggleRecording() }
        super.resignKey()
    }

    override func sendEvent(_ event: NSEvent) {
        guard isRecording else {
            super.sendEvent(event)
            return
        }
        switch event.type {
        case .keyDown:
            if !event.isARepeat {
                save(.key(code: event.keyCode, modifiers: Shortcut.modifiers(in: eventFlags(event))))
            }
        case .flagsChanged:
            if event.keyCode == kVK_CapsLock {
                gesture.interrupt()
                instructions.stringValue = "Choose another key. macOS handles Caps Lock."
            } else if let recorded = gesture.flagsChanged(code: event.keyCode, flags: eventFlags(event)) {
                save(recorded)
            }
        case .keyUp:
            gesture.interrupt()
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel:
            gesture.interrupt()
            super.sendEvent(event)
        default:
            if event.isMediaKeyEvent { gesture.interrupt() }
            super.sendEvent(event)
        }
    }

    private func eventFlags(_ event: NSEvent) -> CGEventFlags {
        event.cgEvent?.flags ?? CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
    }

    private func save(_ recorded: Shortcut) {
        shortcut = recorded
        onSave?(recorded)
        toggleRecording()
    }

    private func updateLabels() {
        shortcutLabel.stringValue = isRecording ? "Waiting for a shortcut…" : shortcut.label
        instructions.stringValue = isRecording
            ? "Press a key or combination. When using only modifiers, release all of them."
            : "This shortcut cycles through the input sources enabled in macOS."
        recordButton.title = isRecording ? "Cancel" : "Record"
    }
}
