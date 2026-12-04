import AppKit
import Carbon

/// What a shortcut or modifier tap switches to: a layout, or the one used before the current one.
public enum SwitchTarget {
    /// Stored in place of an input source ID for "the previous layout".
    public static let previousID = "keyflag.previous"
}

/// A modifier key that switches layouts when pressed and released on its own.
/// Raw values are stored in UserDefaults, so existing values must not change.
public enum ModifierTapKey: String, CaseIterable, Sendable {
    case leftShift, rightShift, leftControl, rightControl, leftOption, rightOption, leftCommand, rightCommand

    public var title: String {
        switch self {
        case .leftShift: "Left ⇧ Shift"
        case .rightShift: "Right ⇧ Shift"
        case .leftControl: "Left ⌃ Control"
        case .rightControl: "Right ⌃ Control"
        case .leftOption: "Left ⌥ Option"
        case .rightOption: "Right ⌥ Option"
        case .leftCommand: "Left ⌘ Command"
        case .rightCommand: "Right ⌘ Command"
        }
    }

    /// The device-dependent bit (NX_DEVICE…KEYMASK) set in an event's flags while this key is down.
    var deviceMask: UInt {
        switch self {
        case .leftControl: 0x0001
        case .leftShift: 0x0002
        case .rightShift: 0x0004
        case .leftCommand: 0x0008
        case .rightCommand: 0x0010
        case .leftOption: 0x0020
        case .rightOption: 0x0040
        case .rightControl: 0x2000
        }
    }

    static func pressed(in flags: UInt) -> Set<ModifierTapKey> {
        Set(allCases.filter { flags & $0.deviceMask != 0 })
    }
}

/// Recognizes a tap: one modifier key pressed and released on its own, quickly, with no other
/// key, click or modifier in between. Pure logic, fed from event monitors.
struct ModifierTapDetector {
    /// Longer presses are holds (e.g. ⇧ held while deciding what to click), not taps.
    static let maximumDuration: TimeInterval = 0.4

    private var candidate: (key: ModifierTapKey, start: TimeInterval)?
    private var pressed: Set<ModifierTapKey> = []

    /// A modifier changed; returns the key if this release completes a tap.
    mutating func flagsChanged(deviceFlags: UInt, at time: TimeInterval) -> ModifierTapKey? {
        let now = ModifierTapKey.pressed(in: deviceFlags)
        defer { pressed = now }
        if pressed.isEmpty, now.count == 1 {
            candidate = (now.first!, time)
            return nil
        }
        guard let candidate else { return nil }
        if now.isEmpty, pressed == [candidate.key] {
            self.candidate = nil
            return time - candidate.start <= Self.maximumDuration ? candidate.key : nil
        }
        // Another modifier joined: a chord such as ⇧⌘, not a tap.
        if now != [candidate.key] { self.candidate = nil }
        return nil
    }

    /// A key, click or scroll while a modifier is down makes it part of a shortcut.
    mutating func otherInput() {
        candidate = nil
    }
}

/// Switches layouts from global shortcuts (Settings.layoutShortcuts) and modifier taps
/// (Settings.modifierTaps), and remembers the previous layout for "Previous Layout".
@MainActor
public final class LayoutSwitcher {
    public static private(set) var shared: LayoutSwitcher?

    private let settings: Settings
    private var observers: [NSObjectProtocol] = []
    private var currentID: String?
    private(set) var previousID: String?
    private var tapDetector = ModifierTapDetector()
    /// Set while a shortcut is being recorded, so pressing a registered one records it
    /// instead of switching.
    var isSuspended = false {
        didSet { registerShortcuts() }
    }

    private lazy var flagsMonitor = EventMonitor(mask: [.flagsChanged]) { [weak self] event in
        self?.flagsChanged(event)
    }

    private lazy var inputMonitor = EventMonitor(
        mask: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
    ) { [weak self] _ in
        self?.tapDetector.otherInput()
    }

    public init(settings: Settings) {
        self.settings = settings
    }

    public func start() {
        Self.shared = self
        currentID = InputSource.current.id
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: InputSourceMonitor.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutChanged() }
        })
        observers.append(center.addObserver(forName: Settings.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applySettings() }
        })
        applySettings()
    }

    private var registeredShortcuts: [String: Shortcut] = [:]

    private func applySettings() {
        if settings.layoutShortcuts != registeredShortcuts { registerShortcuts() }
        if settings.modifierTaps.isEmpty {
            flagsMonitor.stop()
            inputMonitor.stop()
        } else {
            flagsMonitor.start()
            inputMonitor.start()
        }
    }

    private func registerShortcuts() {
        HotKeyCenter.shared.unregisterAll()
        registeredShortcuts = isSuspended ? [:] : settings.layoutShortcuts
        for (target, shortcut) in registeredShortcuts where !shortcut.usesGlobe {
            HotKeyCenter.shared.register(shortcut) { [weak self] in self?.switchTo(target) }
        }
    }

    /// The target of a registered 🌐 shortcut, which `GlobeKeySwitcher` catches itself; nil
    /// while a shortcut is being recorded, so 🌐1 is recorded instead of switching.
    func globeShortcutTarget(for shortcut: Shortcut) -> String? {
        guard shortcut.usesGlobe else { return nil }
        return registeredShortcuts.first { $0.value == shortcut }?.key
    }

    private func layoutChanged() {
        let id = InputSource.current.id
        // The password-field layout is temporary; "Previous" should skip it, and the switch
        // back afterwards then lands on the layout we still hold as current.
        guard !id.isEmpty, id != currentID, !PasswordFieldSwitcher.isEngaged else { return }
        previousID = Self.nextPrevious(old: currentID, new: id, previous: previousID)
        currentID = id
    }

    nonisolated static func nextPrevious(old: String?, new: String, previous: String?) -> String? {
        guard let old, old != new else { return previous }
        return old
    }

    private func flagsChanged(_ event: NSEvent) {
        // During secure input (password fields) other apps' key presses don't reach us, so
        // ⇧ + letter would look like a tap of ⇧. Without Accessibility access neither do.
        guard !IsSecureEventInputEnabled(), Accessibility.isTrusted else {
            tapDetector.otherInput()
            return
        }
        let deviceFlags = UInt(event.cgEvent?.flags.rawValue ?? 0)
        guard let key = tapDetector.flagsChanged(deviceFlags: deviceFlags, at: event.timestamp),
              let target = settings.modifierTaps[key] else { return }
        switchTo(target)
    }

    /// Selects a layout ID, or the previous layout for `SwitchTarget.previousID`.
    public func switchTo(_ target: String) {
        let id = target == SwitchTarget.previousID
            ? Self.previousTarget(previous: previousID, current: currentID,
                                  enabled: InputSource.selectableKeyboardSources().map(\.id))
            : target
        guard let id, let source = InputSource.withID(id), source.isEnabled else {
            NSSound.beep()
            return
        }
        if source != InputSource.current { source.select() }
    }

    /// The layout "Previous Layout" goes to: the one before the current one, or, before any
    /// switch, the first other enabled layout.
    nonisolated static func previousTarget(previous: String?, current: String?, enabled: [String]) -> String? {
        if let previous, previous != current, enabled.contains(previous) { return previous }
        return enabled.first { $0 != current }
    }
}
