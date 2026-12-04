import AppKit

/// Layout Shortcuts…: for "Previous Layout" and each enabled layout, a global shortcut and a
/// modifier key to tap.
@MainActor
final class LayoutShortcutsWindow: NSObject, NSWindowDelegate {
    private let settings: Settings
    private var window: NSWindow?
    private var recorders: [ShortcutRecorder] = []

    init(settings: Settings) {
        self.settings = settings
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        reload()
        NSApp.activate(ignoringOtherApps: true)
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        recorders.forEach { $0.stopRecording() }
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.title = "Layout Shortcuts"
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    private struct Row {
        let target: String
        let title: String
        let image: NSImage?
    }

    private func rows() -> [Row] {
        let previous = Row(target: SwitchTarget.previousID, title: "Previous Layout",
                           image: NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: nil))
        return [previous] + InputSource.selectableKeyboardSources().map {
            Row(target: $0.id, title: $0.localizedName,
                image: InputSourceIcon.image(for: $0, style: settings.flagStyle, height: 16))
        }
    }

    private func reload() {
        guard let window else { return }
        recorders.forEach { $0.stopRecording() }
        recorders.removeAll()
        let shortcuts = settings.layoutShortcuts
        let taps = settings.modifierTaps

        let header = ["", "Shortcut", "Tap Alone"].map { title -> NSTextField in
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            label.textColor = .secondaryLabelColor
            return label
        }
        var gridRows: [[NSView]] = [header]
        for row in rows() {
            let label = NSTextField(labelWithString: row.title)
            let icon = NSImageView(image: row.image ?? NSImage())
            let name = NSStackView(views: [icon, label])
            name.spacing = 6

            let recorder = ShortcutRecorder(shortcut: shortcuts[row.target]) { [weak self] shortcut in
                self?.setShortcut(shortcut, for: row.target)
            }
            recorders.append(recorder)

            let tap = NSPopUpButton(frame: .zero, pullsDown: false)
            tap.addItem(withTitle: "None")
            for key in ModifierTapKey.allCases {
                tap.addItem(withTitle: key.title)
                tap.lastItem?.representedObject = key.rawValue
            }
            if let key = taps.first(where: { $0.value == row.target })?.key {
                tap.selectItem(withTitle: key.title)
            }
            tap.target = self
            tap.action = #selector(tapChanged(_:))
            tap.identifier = NSUserInterfaceItemIdentifier(row.target)

            gridRows.append([name, recorder, tap])
        }

        let grid = NSGridView(views: gridRows)
        grid.rowSpacing = 8
        grid.columnSpacing = 14
        grid.yPlacement = .center
        grid.column(at: 1).width = 150

        let note = NSTextField(wrappingLabelWithString:
            "Shortcuts work in every app. Function keys work alone; other keys need ⌃, ⌥, ⌘ or 🌐. "
            + "🌐 with a key macOS already uses, such as 🌐F or 🌐E, isn't allowed. "
            + "A tapped modifier switches when you press and release it on its own, quickly; it still works as usual in shortcuts. "
            + "🌐 shortcuts and tapping need Accessibility access. Caps Lock can switch too: see Input Sources in Keyboard Settings.")
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 440

        let stack = NSStackView(views: [grid, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            note.widthAnchor.constraint(equalToConstant: 440),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
    }

    private func setShortcut(_ shortcut: Shortcut?, for target: String) {
        settings.layoutShortcuts = Self.assigning(shortcut, to: target, in: settings.layoutShortcuts)
        reload()
    }

    /// Gives `target` the shortcut, taking it away from any other target that had it.
    nonisolated static func assigning(_ shortcut: Shortcut?, to target: String,
                                      in shortcuts: [String: Shortcut]) -> [String: Shortcut] {
        var result = shortcuts.filter { $0.value != shortcut }
        result[target] = shortcut
        return result
    }

    @objc private func tapChanged(_ sender: NSPopUpButton) {
        guard let target = sender.identifier?.rawValue else { return }
        let key = (sender.selectedItem?.representedObject as? String).flatMap(ModifierTapKey.init(rawValue:))
        settings.modifierTaps = Self.assigning(key, to: target, in: settings.modifierTaps)
        reload()
    }

    /// Gives `target` the tap key (or none), taking the key away from any other target.
    nonisolated static func assigning(_ key: ModifierTapKey?, to target: String,
                                      in taps: [ModifierTapKey: String]) -> [ModifierTapKey: String] {
        var result = taps.filter { $0.value != target }
        if let key { result[key] = target }
        return result
    }
}

/// A button that shows a shortcut and records a new one when clicked, plus a button to clear it.
@MainActor
final class ShortcutRecorder: NSStackView {
    private let onChange: @MainActor (Shortcut?) -> Void
    private var shortcut: Shortcut?
    private let button = NSButton(title: "", target: nil, action: nil)
    private let clear = NSButton(title: "", target: nil, action: nil)
    private var monitor: Any?

    init(shortcut: Shortcut?, onChange: @escaping @MainActor (Shortcut?) -> Void) {
        self.shortcut = shortcut
        self.onChange = onChange
        super.init(frame: .zero)
        spacing = 4
        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(toggleRecording)
        button.widthAnchor.constraint(equalToConstant: 120).isActive = true
        clear.isBordered = false
        clear.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear Shortcut")
        clear.contentTintColor = .tertiaryLabelColor
        clear.target = self
        clear.action = #selector(clearShortcut)
        addArrangedSubview(button)
        addArrangedSubview(clear)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var isRecording: Bool { monitor != nil }

    private func update() {
        if isRecording {
            button.title = "Type Shortcut…"
        } else {
            button.title = shortcut?.displayString ?? "Record Shortcut"
        }
        clear.isHidden = shortcut == nil || isRecording
    }

    @objc private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        // Registered shortcuts would switch layouts instead of reaching us.
        LayoutSwitcher.shared?.isSuspended = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.record(event) }
            return nil
        }
        update()
    }

    func stopRecording() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        LayoutSwitcher.shared?.isSuspended = false
        update()
    }

    private func record(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(Shortcut.relevantModifiers)
        if modifiers.isEmpty, event.keyCode == 53 { // Escape cancels
            return stopRecording()
        }
        if modifiers.isEmpty, event.keyCode == 51 || event.keyCode == 117 { // Delete clears
            stopRecording()
            return clearShortcut()
        }
        let candidate = Shortcut(keyCode: event.keyCode, modifiers: modifiers)
        guard candidate.isValid else { return NSSound.beep() }
        shortcut = candidate
        stopRecording()
        onChange(candidate)
    }

    @objc private func clearShortcut() {
        shortcut = nil
        update()
        onChange(nil)
    }
}
