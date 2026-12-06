import AppKit

/// What the menu bar item shows.
/// Raw values are stored in UserDefaults, so existing values must not change. Values 0 (Hide,
/// which left no way to reach the menu) and 1 (the KeyFlag icon) were removed; they now read
/// as missing and fall back to the default.
public enum StatusbarIconMode: Int, CaseIterable, Sendable {
    case inputSource = 2
    case inputSourceWithName = 3

    public var title: String {
        switch self {
        case .inputSource: "Current Input Source"
        case .inputSourceWithName: "Current Input Source with Name"
        }
    }
}

/// Which flags stand for keyboard layouts.
/// Raw values are stored in UserDefaults, so existing values must not change.
public enum FlagStyle: Int, CaseIterable, Sendable {
    /// The icons macOS itself shows (letters on macOS 12.4+).
    case system = 0
    /// Our own vector flags, styled after the Mac OS X input menu.
    case classic = 1
    // 2 was the removed famfamfam "Pixel" style; it now reads as missing → Classic.
    /// Apple Color Emoji flags.
    case emoji = 3
    /// The classic flags, waving.
    case waving = 4
    /// Simplified coats of arms on a shield; flags without one fall back to the emoji.
    case coatOfArms = 5

    public var title: String {
        switch self {
        case .system: "Off (macOS Icons)"
        case .classic: "Classic"
        case .emoji: "Emoji"
        case .waving: "Waving"
        case .coatOfArms: "Coat of Arms"
        }
    }
}

/// Recolors the cursor indicator for layouts whose icon is a see-through template.
/// Raw values are stored in UserDefaults, so existing values must not change. 1 was Gray,
/// too close to Disabled to be useful; it now reads as missing → Disabled.
public enum IndicatorTint: Int, CaseIterable, Sendable {
    case disabled = 0
    case red = 2
    case amber = 5
    case green = 3
    case blue = 4

    public var title: String {
        switch self {
        case .disabled: "Disabled"
        case .red: "Red"
        case .amber: "Amber"
        case .green: "Green"
        case .blue: "Blue"
        }
    }

    public var color: NSColor? {
        switch self {
        case .disabled: nil
        case .red: .systemRed
        case .amber: NSColor(srgbRed: 1, green: 0.75, blue: 0, alpha: 1)
        case .green: .systemGreen
        case .blue: .systemBlue
        }
    }
}

/// User preferences, persisted in UserDefaults. Every change posts `didChangeNotification`.
@MainActor
public final class Settings {
    public static let shared = Settings()
    public static let didChangeNotification = Notification.Name("KeyFlagSettingsDidChange")

    enum Key: String {
        case statusbarIconMode
        case indicatorTint
        case reduceIndicatorSize
        case flagStyle
        /// Replaced by flagStyle; read once to migrate.
        case returnFlags
        case showCursorIndicator
        case hideIndicatorWhileTyping
        case showCapsLockState
        case unsupportedInputSourceWarningsShown
        case keyboardViewerShortcutOffered
        case rememberLayoutPerApp
        case appLayouts
        case showIndicatorAtCaret
        case flashOnLayoutChange
        case flagOverrides
        case excludedApps
        case layoutShortcuts
        case modifierTaps
        case passwordLayoutID
        case replaceGlobePopup
        case alwaysShowVariantMarks
    }


    private let defaults: UserDefaults
    private let notificationCenter: NotificationCenter

    public init(defaults: UserDefaults = .standard, notificationCenter: NotificationCenter = .default) {
        self.defaults = defaults
        self.notificationCenter = notificationCenter
    }

    public var statusbarIconMode: StatusbarIconMode {
        get { StatusbarIconMode(rawValue: integer(.statusbarIconMode)) ?? .inputSource }
        set { store(newValue.rawValue, .statusbarIconMode) }
    }

    public var indicatorTint: IndicatorTint {
        get { IndicatorTint(rawValue: integer(.indicatorTint)) ?? .disabled }
        set { store(newValue.rawValue, .indicatorTint) }
    }

    public var reduceIndicatorSize: Bool {
        get { bool(.reduceIndicatorSize, default: false) }
        set { store(newValue, .reduceIndicatorSize) }
    }

    /// Flags instead of the letter icons macOS 12.4+ uses. Before this setting existed,
    /// "Bring Back Flags" (returnFlags) was an on/off switch; off maps to `.system`.
    public var flagStyle: FlagStyle {
        get {
            let stored = integer(.flagStyle)
            if let style = FlagStyle(rawValue: stored) { return style }
            if stored != -1 { return .classic } // a removed style, such as Pixel
            return bool(.returnFlags, default: true) ? .classic : .system
        }
        set { store(newValue.rawValue, .flagStyle) }
    }

    public var showCursorIndicator: Bool {
        get { bool(.showCursorIndicator, default: true) }
        set { store(newValue, .showCursorIndicator) }
    }

    public var hideIndicatorWhileTyping: Bool {
        get { bool(.hideIndicatorWhileTyping, default: true) }
        set { store(newValue, .hideIndicatorWhileTyping) }
    }

    /// Mark the indicator and menu bar icon while Caps Lock is on.
    public var showCapsLockState: Bool {
        get { bool(.showCapsLockState, default: true) }
        set { store(newValue, .showCapsLockState) }
    }

    /// Mark layout variants ("PC", "QWERTY") even when no other enabled layout shares their
    /// flag. Off, a variant is marked only when it would otherwise look like another layout.
    public var alwaysShowVariantMarks: Bool {
        get { bool(.alwaysShowVariantMarks, default: false) }
        set { store(newValue, .alwaysShowVariantMarks) }
    }

    /// Input source IDs we already warned the user about.
    public var unsupportedInputSourceWarningsShown: [String] {
        get { defaults.stringArray(forKey: Key.unsupportedInputSourceWarningsShown.rawValue) ?? [] }
        set { store(newValue, .unsupportedInputSourceWarningsShown) }
    }

    /// Whether we already offered to add the Keyboard Viewer shortcut.
    public var keyboardViewerShortcutOffered: Bool {
        get { bool(.keyboardViewerShortcutOffered, default: false) }
        set { store(newValue, .keyboardViewerShortcutOffered) }
    }

    /// Switch to the layout last used in an app when it comes to the front.
    public var rememberLayoutPerApp: Bool {
        get { bool(.rememberLayoutPerApp, default: false) }
        set { store(newValue, .rememberLayoutPerApp) }
    }

    /// Bundle ID → input source ID last used in that app, for `rememberLayoutPerApp`.
    public var appLayouts: [String: String] {
        get { defaults.dictionary(forKey: Key.appLayouts.rawValue) as? [String: String] ?? [:] }
        set { store(newValue, .appLayouts) }
    }

    /// Briefly show the flag next to the text caret after a click into a text field or a layout switch.
    public var showIndicatorAtCaret: Bool {
        get { bool(.showIndicatorAtCaret, default: false) }
        set { store(newValue, .showIndicatorAtCaret) }
    }

    /// Briefly show a large flag in the middle of the screen when the layout switches.
    public var flashOnLayoutChange: Bool {
        get { bool(.flashOnLayoutChange, default: false) }
        set { store(newValue, .flashOnLayoutChange) }
    }

    /// Switch layouts on a press of 🌐 ourselves, so the flash shows instead of macOS's own input
    /// source popup. Only takes effect while `flashOnLayoutChange` is on.
    public var replaceGlobePopup: Bool {
        get { bool(.replaceGlobePopup, default: false) }
        set { store(newValue, .replaceGlobePopup) }
    }

    /// Input source ID → ISO country code (or `FlagMapping.systemIconOverride`) chosen by the user,
    /// replacing the flag `FlagMapping` would pick.
    public var flagOverrides: [String: String] {
        get { defaults.dictionary(forKey: Key.flagOverrides.rawValue) as? [String: String] ?? [:] }
        set { store(newValue, .flagOverrides) }
    }

    /// Bundle IDs of apps where neither indicator shows (terminals, whose whole window is one text area).
    public var excludedApps: [String] {
        get { defaults.stringArray(forKey: Key.excludedApps.rawValue) ?? [] }
        set { store(newValue, .excludedApps) }
    }

    public func isExcluded(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return excludedApps.contains(bundleID)
    }

    /// Switch target (an input source ID or `SwitchTarget.previousID`) → global shortcut.
    public var layoutShortcuts: [String: Shortcut] {
        get {
            let raw = defaults.dictionary(forKey: Key.layoutShortcuts.rawValue) as? [String: [String: Int]] ?? [:]
            return raw.compactMapValues(Shortcut.init(plist:))
        }
        set { store(newValue.mapValues(\.plist), .layoutShortcuts) }
    }

    /// Modifier key tapped alone → switch target (an input source ID or `SwitchTarget.previousID`).
    public var modifierTaps: [ModifierTapKey: String] {
        get {
            let raw = defaults.dictionary(forKey: Key.modifierTaps.rawValue) as? [String: String] ?? [:]
            return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
                ModifierTapKey(rawValue: key).map { ($0, value) }
            })
        }
        set {
            store(Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.rawValue, $0.value) }), .modifierTaps)
        }
    }

    /// The layout to switch to while a password field has focus, or nil to leave the layout alone.
    public var passwordLayoutID: String? {
        get { defaults.string(forKey: Key.passwordLayoutID.rawValue) }
        set {
            if let newValue {
                store(newValue, .passwordLayoutID)
            } else {
                defaults.removeObject(forKey: Key.passwordLayoutID.rawValue)
                notificationCenter.post(name: Self.didChangeNotification, object: self)
            }
        }
    }

    private func bool(_ key: Key, default value: Bool) -> Bool {
        defaults.object(forKey: key.rawValue) as? Bool ?? value
    }

    /// Missing keys read as -1 so the enum getters fall back to their default case.
    private func integer(_ key: Key) -> Int {
        defaults.object(forKey: key.rawValue) as? Int ?? -1
    }

    private func store(_ value: Any, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
        notificationCenter.post(name: Self.didChangeNotification, object: self)
    }
}
