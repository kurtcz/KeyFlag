import AppKit

/// The menu bar item and its menu. The menu is rebuilt each time it opens.
///
/// Order: layouts, the system Input menu's items, the Accessibility prompt when needed, the
/// Switching, Indicator, Flags and Menu Bar Icon submenus, then app items. Titles use
/// macOS 13+ wording ("Keyboard Settings", not "Preferences") and title case.
@MainActor
public final class StatusMenu: NSObject, NSMenuDelegate {
    private let settings: Settings
    private var statusItem: NSStatusItem?
    private var observers: [NSObjectProtocol] = []
    /// Draws the waving flag over the button, which holds an empty image of the same size.
    private let flagView = FrameLayerView()
    private lazy var animator = FlagAnimator { [weak self] image in
        self?.flagView.show(image)
    }

    public init(settings: Settings) {
        self.settings = settings
    }

    public func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        let center = NotificationCenter.default
        for name in [InputSourceMonitor.didChangeNotification, Settings.didChangeNotification, CapsLockMonitor.didChangeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateIcon() }
            })
        }
        updateIcon()
    }

    public func updateIcon() {
        guard let item = statusItem, let button = item.button else { return }
        let mode = settings.statusbarIconMode
        // macOS remembers a hidden status item across launches; the icon is the only way
        // into the app, so always show it (it may have been hidden by an older version).
        item.isVisible = true
        let source = InputSource.current
        var frames = InputSourceIcon.frames(for: source, style: settings.flagStyle, height: 16)
        if settings.showCapsLockState && CapsLockMonitor.shared.isOn {
            frames = InputSourceIcon.addingCapsLockBadge(frames)
        }
        button.title = mode == .inputSourceWithName ? " \(source.localizedName)" : ""
        button.imagePosition = .imageLeading
        if frames.count > 1 {
            // A placeholder keeps the button's size and title spacing.
            button.image = NSImage(size: frames[0].size)
            if flagView.superview !== button {
                button.addSubview(flagView)
                flagView.autoresizingMask = [.maxXMargin, .minYMargin, .maxYMargin]
            }
            button.layoutSubtreeIfNeeded()
            flagView.frame = button.cell?.imageRect(forBounds: button.bounds)
                ?? NSRect(origin: .zero, size: frames[0].size)
            flagView.isHidden = false
            animator.show(frames)
        } else {
            animator.stop()
            flagView.isHidden = true
            button.image = frames[0]
        }
    }

    // MARK: - Menu

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        CapsLockMonitor.shared.refresh()

        let current = InputSource.current
        for source in InputSource.selectableKeyboardSources() {
            let item = action(source.localizedName, #selector(selectInputSource(_:)))
            item.representedObject = source.id
            item.state = source == current ? .on : .off
            item.image = InputSourceIcon.image(for: source, style: settings.flagStyle, height: 16)
            menu.addItem(item)
        }
        menu.addItem(.separator())

        // As in macOS's own Input menu, which this one stands in for.
        menu.addItem(action("Show Emoji & Symbols", #selector(showEmojiAndSymbols)).symbol("face.smiling"))
        menu.addItem(action("Show Keyboard Viewer", #selector(showKeyboardViewer)).symbol("keyboard"))
        menu.addItem(action("Open Keyboard Settings…", #selector(openKeyboardSettings)).symbol("gearshape"))
        menu.addItem(.separator())

        if !Accessibility.isTrusted {
            menu.addItem(action("Grant Accessibility Access…", #selector(grantAccessibility)).symbol("exclamationmark.triangle")
                .tip("The indicators, Layout in Password Fields and modifier-tap shortcuts need Accessibility access."))
            menu.addItem(.separator())
        }

        menu.addItem(switchingMenu())
        menu.addItem(indicatorMenu())
        menu.addItem(flagsMenu())
        menu.addItem(submenu(
            "Menu Bar Icon",
            options: StatusbarIconMode.allCases.map { ($0.title, $0.rawValue) },
            selected: settings.statusbarIconMode.rawValue,
            action: #selector(selectStatusbarMode(_:))
        ).symbol("menubar.rectangle"))
        menu.addItem(.separator())

        menu.addItem(toggle("Launch at Login", LoginItem.isEnabled, #selector(toggleLaunchAtLogin)).symbol("togglepower"))
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(Updater.checkForUpdates(_:)), keyEquivalent: "")
        updates.target = Updater.shared
        updates.symbol("arrow.triangle.2.circlepath")
        menu.addItem(updates)
        let about = action("About KeyFlag", #selector(showAbout))
        about.image = Bundle.main.image(forResource: "MenuIcon") // just the two flags from the app icon
        menu.addItem(about)
        menu.addItem(NSMenuItem(title: "Quit KeyFlag", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            .symbol("power"))
    }

    /// Switching ▸ how and when KeyFlag changes the layout for you, then the flash that marks each change
    /// and the 🌐 switch that relies on it.
    private func switchingMenu() -> NSMenuItem {
        let menu = NSMenu()
        menu.autoenablesItems = false // keeps Replace macOS 🌐 Popup greyed out while it can't apply
        menu.addItem(toggle("Remember Layout for Each App", settings.rememberLayoutPerApp, #selector(toggleRememberPerApp))
            .symbol("macwindow.on.rectangle")
            .tip("Switches to the layout you last used in an app when it comes to the front. "
                + "Turn off \u{201C}Automatically switch to a document's input source\u{201D} in Keyboard Settings so the two don't compete."))
        menu.addItem(passwordLayoutMenu())
        menu.addItem(action("Layout Shortcuts…", #selector(showLayoutShortcuts))
            .symbol("command")
            .tip("Global shortcuts and modifier taps (such as right ⇧ on its own) that switch to a layout or back to the previous one."))
        menu.addItem(.separator())
        menu.addItem(toggle("Flash on Layout Change", settings.flashOnLayoutChange, #selector(toggleFlash))
            .symbol("rectangle.inset.filled")
            .tip("Shows a large flag and the layout's name in the middle of the screen for a moment after each switch."))
        let globeSetUp = GlobeKeySwitcher.globeSetToChangeInputSource(GlobeKeySwitcher.globeUsageType())
        let enoughLayouts = InputSource.selectableKeyboardSources().count > 1
        let replaceGlobePopup = toggle("Replace macOS 🌐 Popup", settings.replaceGlobePopup, #selector(toggleReplaceGlobePopup))
            .symbol("globe")
            .tip("When you press 🌐, KeyFlag switches to the next layout itself, so you see its flash instead of macOS's popup with the layout's name. "
                + "🌐 with another key, such as 🌐F, still works."
                + (settings.flashOnLayoutChange ? "" : " Needs Flash on Layout Change.")
                + (globeSetUp ? "" : " Needs \u{201C}Press 🌐 key to\u{201D} set to Change Input Source in Keyboard Settings.")
                + (enoughLayouts ? "" : " Needs at least two layouts.")
                + (Accessibility.isTrusted ? "" : " Needs Accessibility access."))
        // Greyed out, but keeps its tick, while it can't do anything: no flash to stand in for the
        // popup, 🌐 set to something else, or nothing to switch to.
        replaceGlobePopup.isEnabled = settings.flashOnLayoutChange && globeSetUp && enoughLayouts
        menu.addItem(replaceGlobePopup)

        let parent = NSMenuItem(title: "Switching", action: nil, keyEquivalent: "")
        parent.submenu = menu
        return parent.symbol("arrow.left.arrow.right")
    }

    /// Indicator ▸ where the indicator shows, then how it behaves and looks.
    private func indicatorMenu() -> NSMenuItem {
        let trusted = Accessibility.isTrusted
        let needsAccess = trusted ? "" : " Needs Accessibility access."
        let menu = NSMenu()
        menu.autoenablesItems = false // keeps Fix Translucent Indicator greyed out when it can't apply
        menu.addItem(toggle("Next to Pointer", settings.showCursorIndicator, #selector(toggleShowCursorIndicator))
            .symbol("cursorarrow")
            .tip("Shows the current layout next to the pointer whenever it's over a text field." + needsAccess))
        menu.addItem(toggle("At Text Caret", settings.showIndicatorAtCaret, #selector(toggleShowAtCaret))
            .symbol("character.cursor.ibeam")
            .tip("Shows the current layout beside the text caret when you click into a text field or switch layouts, until you click elsewhere or focus moves. Follows Hide While Typing: with it off, typing into a field shows it too. "
                + "Some apps don't report where their caret is." + needsAccess))
        menu.addItem(excludedAppsMenu.makeItem())
        menu.addItem(.separator())
        menu.addItem(toggle("Hide While Typing", settings.hideIndicatorWhileTyping, #selector(toggleHideWhileTyping))
            .symbol("eye.slash")
            .tip("Hides the indicator while you type, scroll or drag, until you move the pointer or switch layouts. With the indicator at the text caret, hides that one as you type too; off, it moves along with the caret."
                + needsAccess))
        menu.addItem(toggle("Show Caps Lock State", settings.showCapsLockState, #selector(toggleShowCapsLock))
            .symbol("capslock")
            .tip("Adds ⇪ to the indicator and the menu bar icon while Caps Lock is on."))
        menu.addItem(toggle("Always Show Variant Mark", settings.alwaysShowVariantMarks, #selector(toggleAlwaysShowVariantMarks))
            .symbol("tag")
            .tip("Marks a layout variant on its flag, such as PC or QWERTY, even when no other enabled layout shows the same flag. Off, the mark appears only to tell two layouts with the same flag apart."))
        menu.addItem(toggle("Reduce Size", settings.reduceIndicatorSize, #selector(toggleReduceSize))
            .symbol("arrow.down.right.and.arrow.up.left"))
        // Flags are never tinted, so this only does something while an input source shows
        // macOS's own icon.
        let tintApplies = InputSource.selectableKeyboardSources().contains {
            InputSourceIcon.showsSystemIcon($0, style: settings.flagStyle)
        }
        let tint = submenu(
            "Fix Translucent Indicator",
            options: IndicatorTint.allCases.map { ($0.title, $0.rawValue) },
            selected: settings.indicatorTint.rawValue,
            action: #selector(selectTint(_:))
        ).symbol("circle.lefthalf.filled")
            .tip("macOS's own icons for layouts and input methods are see-through and can be hard to see next to the pointer. Pick a color to fill them."
                + (tintApplies ? "" : " Every input source shows a flag, and flags keep their own colors."))
        tint.isEnabled = tintApplies
        menu.addItem(tint)

        let parent = NSMenuItem(title: "Indicator", action: nil, keyEquivalent: "")
        parent.submenu = menu
        return parent.symbol("cursorarrow.rays")
    }

    /// Flags ▸ the style, then under a header each layout ▸ (Automatic, macOS Icon, every
    /// country). The country lists are long, so each is filled only when opened. The layouts sit
    /// right in this menu rather than in a submenu of their own, to keep the lists three levels deep.
    private func flagsMenu() -> NSMenuItem {
        let parent = submenu(
            "Flags",
            options: FlagStyle.allCases.map { ($0.title, $0.rawValue) },
            selected: settings.flagStyle.rawValue,
            action: #selector(selectFlagStyle(_:))
        )
        guard let menu = parent.submenu else { return parent }
        menu.addItem(.separator())
        let header = NSMenuItem.header("Flag for Each Layout")
        header.toolTip = "Pick the flag a layout shows, e.g. the British flag for U.S. English, or keep macOS's icon for it."
        menu.addItem(header)

        flagChoiceMenus.removeAll()
        let overrides = settings.flagOverrides
        for source in InputSource.selectableKeyboardSources() {
            let item = NSMenuItem(title: source.localizedName, action: nil, keyEquivalent: "")
            item.image = InputSourceIcon.image(for: source, style: settings.flagStyle, height: 16)
            item.indentationLevel = 1
            if overrides[source.id] != nil { item.state = .mixed } // marks a custom choice
            item.toolTip = header.toolTip
            let choices = FlagChoiceMenu(source: source, settings: settings)
            flagChoiceMenus.append(choices)
            let submenu = NSMenu()
            submenu.delegate = choices
            item.submenu = submenu
            menu.addItem(item)
        }
        return parent.symbol("flag")
            .tip("Flags for keyboard layouts. Input methods keep their own icons.")
    }

    /// Layout in Password Fields ▸ Don't Switch, then the Latin keyboard layouts.
    private func passwordLayoutMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Layout in Password Fields", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        let chosen = settings.passwordLayoutID
        let off = toggle("Don't Switch", chosen == nil, #selector(selectPasswordLayout(_:)))
        menu.addItem(off)
        menu.addItem(.separator())
        for source in InputSource.selectableKeyboardSources() where source.isKeyboardLayout && source.isASCIICapable {
            let item = toggle(source.localizedName, source.id == chosen, #selector(selectPasswordLayout(_:)))
            item.representedObject = source.id
            item.image = InputSourceIcon.image(for: source, style: settings.flagStyle, height: 16)
            menu.addItem(item)
        }
        parent.submenu = menu
        parent.state = chosen == nil ? .off : .on
        return parent.symbol("key")
            .tip("Switches to this layout while a password field has focus and back afterwards, so passwords are typed the same everywhere."
                + (Accessibility.isTrusted ? "" : " Needs Accessibility access."))
    }

    private var flagChoiceMenus: [FlagChoiceMenu] = []
    private lazy var shortcutsWindow = LayoutShortcutsWindow(settings: settings)
    private lazy var excludedAppsMenu = ExcludedAppsMenu(settings: settings)

    private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    private func toggle(_ title: String, _ isOn: Bool, _ selector: Selector) -> NSMenuItem {
        let item = action(title, selector)
        item.state = isOn ? .on : .off
        return item
    }

    private func submenu(_ title: String, options: [(String, Int)], selected: Int, action selector: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu()
        for (optionTitle, value) in options {
            let item = toggle(optionTitle, value == selected, selector)
            item.tag = value
            menu.addItem(item)
        }
        parent.submenu = menu
        return parent
    }

    // MARK: - Actions

    @objc private func selectInputSource(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        InputSource.withID(id)?.select()
    }

    @objc private func selectPasswordLayout(_ sender: NSMenuItem) {
        settings.passwordLayoutID = sender.representedObject as? String
    }

    @objc private func showLayoutShortcuts() { shortcutsWindow.show() }

    @objc private func toggleShowCursorIndicator() { settings.showCursorIndicator.toggle() }
    @objc private func toggleShowAtCaret() { settings.showIndicatorAtCaret.toggle() }
    @objc private func toggleFlash() { settings.flashOnLayoutChange.toggle() }
    @objc private func toggleReplaceGlobePopup() { settings.replaceGlobePopup.toggle() }
    @objc private func toggleRememberPerApp() {
        settings.rememberLayoutPerApp.toggle()
        // Start fresh, so layouts remembered long ago don't jump back unexpectedly.
        if !settings.rememberLayoutPerApp { settings.appLayouts = [:] }
    }
    @objc private func toggleHideWhileTyping() { settings.hideIndicatorWhileTyping.toggle() }
    @objc private func toggleShowCapsLock() { settings.showCapsLockState.toggle() }
    @objc private func toggleReduceSize() { settings.reduceIndicatorSize.toggle() }
    @objc private func toggleAlwaysShowVariantMarks() { settings.alwaysShowVariantMarks.toggle() }

    @objc private func selectFlagStyle(_ sender: NSMenuItem) {
        settings.flagStyle = FlagStyle(rawValue: sender.tag) ?? .classic
    }

    @objc private func selectTint(_ sender: NSMenuItem) {
        settings.indicatorTint = IndicatorTint(rawValue: sender.tag) ?? .disabled
    }

    @objc private func selectStatusbarMode(_ sender: NSMenuItem) {
        settings.statusbarIconMode = StatusbarIconMode(rawValue: sender.tag) ?? .inputSource
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }

    @objc private func openKeyboardSettings() { SystemActions.openKeyboardSettings() }
    @objc private func showKeyboardViewer() { SystemActions.showKeyboardViewer() }
    @objc private func showEmojiAndSymbols() { SystemActions.showEmojiAndSymbols() }
    @objc private func grantAccessibility() { Accessibility.requestTrust() }

    private lazy var aboutWindow = AboutWindow()

    @objc private func showAbout() { aboutWindow.show() }
}

private extension NSMenuItem {
    /// A section title: a disabled item at full size, with the items under it indented. Not
    /// macOS 14's `sectionHeader`, whose small text is too easy to miss in the long flag lists.
    static func header(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    /// Sets an SF Symbol as the item's image; on systems that lack the symbol the item just has no image.
    @discardableResult
    func symbol(_ name: String) -> NSMenuItem {
        image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        return self
    }

    @discardableResult
    func tip(_ text: String) -> NSMenuItem {
        toolTip = text
        return self
    }
}

/// The flag choices for one layout: Automatic, macOS Icon and every country.
@MainActor
private final class FlagChoiceMenu: NSObject, NSMenuDelegate {
    private let source: InputSource
    private let settings: Settings

    init(source: InputSource, settings: Settings) {
        self.source = source
        self.settings = settings
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.items.isEmpty else { return }
        let chosen = settings.flagOverrides[source.id]
        // Menus show still images: Waving would render every frame, so it shows Classic here.
        let style: FlagStyle = switch settings.flagStyle {
        case .emoji, .coatOfArms: settings.flagStyle
        case .system, .classic, .waving: .classic
        }

        let automaticCountry = FlagMapping.countryCode(inputSourceID: source.id, languages: source.languages)
        let automaticName = automaticCountry.flatMap { FlagMapping.name(forFlag: $0) }
        let automatic = item(automaticName.map { "Automatic (\($0))" } ?? "Automatic", value: nil, selected: chosen == nil)
        automatic.image = automaticCountry.flatMap { FlagArt.image(countryCode: $0, style: style) }
        menu.addItem(automatic)
        let system = item("macOS Icon", value: FlagMapping.systemIconOverride, selected: chosen == FlagMapping.systemIconOverride)
        system.image = InputSourceIcon.scaled(InputSourceIcon.systemImage(for: source), toHeight: 16)
        menu.addItem(system)
        menu.addItem(.separator())

        for group in SpecialFlag.Group.allCases {
            menu.addItem(.header(group.rawValue))
            for flag in SpecialFlag.inGroup(group) {
                let entry = item(flag.name, value: flag.code, selected: chosen == flag.code)
                entry.image = FlagArt.image(countryCode: flag.code, style: style)
                entry.indentationLevel = 1
                menu.addItem(entry)
            }
            menu.addItem(.separator())
        }

        menu.addItem(.header("Countries"))
        for (code, name) in FlagMapping.selectableCountries() {
            let country = item(name, value: code, selected: chosen == code)
            country.image = FlagArt.image(countryCode: code, style: style)
            country.indentationLevel = 1
            menu.addItem(country)
        }
    }

    private func item(_ title: String, value: String?, selected: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = value
        item.state = selected ? .on : .off
        return item
    }

    @objc private func choose(_ sender: NSMenuItem) {
        settings.flagOverrides[source.id] = sender.representedObject as? String
    }
}
