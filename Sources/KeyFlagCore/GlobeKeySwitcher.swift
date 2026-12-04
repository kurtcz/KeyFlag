import AppKit
import Carbon

/// Recognizes a press of 🌐 on its own: down and up with no other key in between, so 🌐F
/// (full screen) and 🌐 + arrows stay shortcuts. Pure logic, fed from the event tap.
struct GlobeKeyDetector {
    /// The key code the 🌐 key sends alongside its fn modifier change.
    static let keyCode: Int64 = 179

    enum Outcome: Equatable {
        /// Not the 🌐 key: let it through.
        case pass
        /// The 🌐 key: keep it from macOS, which would otherwise switch and show its popup.
        case swallow
        /// The 🌐 key released after a press on its own: keep it from macOS and switch.
        case swallowAndSwitch
    }

    private var isDown = false
    private var usedWithOtherKey = false

    mutating func keyDown(keyCode: Int64, isRepeat: Bool) -> Outcome {
        guard keyCode == Self.keyCode else {
            if isDown { usedWithOtherKey = true }
            return .pass
        }
        if !isRepeat || !isDown {
            isDown = true
            usedWithOtherKey = false
        }
        return .swallow
    }

    mutating func keyUp(keyCode: Int64) -> Outcome {
        guard keyCode == Self.keyCode else { return .pass }
        defer { isDown = false }
        return isDown && !usedWithOtherKey ? .swallowAndSwitch : .swallow
    }
}

/// Settings.replaceGlobePopup: takes the 🌐 key over from macOS and switches layouts itself.
/// macOS shows its own input source popup when 🌐 switches (always in Chrome, elsewhere
/// when no text field has focus); a switch made through the TIS API shows none, so only
/// KeyFlag's flash marks it. Works only while Flash on Layout Change is on, since the flash is
/// what replaces the popup. Needs Accessibility access for the event tap.
/// Stands aside, leaving 🌐 to macOS, unless 🌐 is set to change the input source and there
/// are at least two layouts, so it never takes over the emoji picker or dictation.
///
/// The same tap catches 🌐 layout shortcuts (🌐1 and the like), which Carbon hot keys can't
/// register, so it runs while either is in use.
@MainActor
public final class GlobeKeySwitcher {
    private let settings: Settings
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var detector = GlobeKeyDetector()
    /// Set when a 🌐 press was left to macOS, so its release goes there too.
    private var leavingGlobeToMacOS = false
    /// Replace macOS 🌐 Popup is on and can work (Flash on Layout Change is on too).
    private var replacesPopup = false
    /// Keys whose 🌐 shortcut fired, so their release is kept from the app too.
    private var swallowedKeys: Set<Int64> = []
    private var retryTimer: Timer?
    private var observer: NSObjectProtocol?

    public init(settings: Settings) {
        self.settings = settings
    }

    public func start() {
        observer = NotificationCenter.default.addObserver(
            forName: Settings.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
    }

    private func update() {
        replacesPopup = settings.replaceGlobePopup && settings.flashOnLayoutChange
        let hasGlobeShortcuts = settings.layoutShortcuts.values.contains(where: \.usesGlobe)
        if replacesPopup || hasGlobeShortcuts {
            if tap == nil { installTap() }
            // Without Accessibility access the tap can't be made; try again once it's granted.
            if tap == nil, retryTimer == nil {
                retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.update() }
                }
            } else if tap != nil {
                retryTimer?.invalidate()
                retryTimer = nil
            }
        } else {
            retryTimer?.invalidate()
            retryTimer = nil
            removeTap()
        }
    }

    private func installTap() {
        guard Accessibility.isTrusted else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: globeKeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        runLoopSource = source
        detector = GlobeKeyDetector()
        swallowedKeys = []
    }

    private func removeTap() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        runLoopSource = nil
    }

    /// Called on the main run loop for every key event; returns whether to swallow it.
    fileprivate func shouldSwallow(type: CGEventType, keyCode: Int64, flags: CGEventFlags, isRepeat: Bool) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            detector = GlobeKeyDetector()
            swallowedKeys = []
            return false
        case .keyDown:
            if keyCode == GlobeKeyDetector.keyCode {
                guard replacesPopup else { return false }
                if !isRepeat {
                    leavingGlobeToMacOS = !Self.globeChangesInputSource(
                        usageType: Self.globeUsageType(),
                        layoutCount: InputSource.selectableKeyboardSources().count
                    )
                }
                if leavingGlobeToMacOS { return false }
                return detector.keyDown(keyCode: keyCode, isRepeat: isRepeat) != .pass
            }
            // Any other key while 🌐 is down makes 🌐 part of a shortcut, not a press on its own.
            _ = detector.keyDown(keyCode: keyCode, isRepeat: isRepeat)
            if swallowedKeys.contains(keyCode) { return true } // auto-repeat of a 🌐 shortcut
            let modifiers = NSEvent.ModifierFlags(rawValue: UInt(flags.rawValue))
            let shortcut = Shortcut(keyCode: UInt16(truncatingIfNeeded: keyCode), modifiers: modifiers)
            guard !isRepeat, let target = LayoutSwitcher.shared?.globeShortcutTarget(for: shortcut) else { return false }
            swallowedKeys.insert(keyCode)
            LayoutSwitcher.shared?.switchTo(target)
            return true
        case .keyUp:
            if swallowedKeys.remove(keyCode) != nil { return true }
            if keyCode == GlobeKeyDetector.keyCode {
                guard replacesPopup else { return false }
                if leavingGlobeToMacOS {
                    leavingGlobeToMacOS = false
                    return false
                }
            }
            switch detector.keyUp(keyCode: keyCode) {
            case .pass: return false
            case .swallow: return true
            case .swallowAndSwitch:
                switchToNext()
                return true
            }
        default:
            return false
        }
    }

    private func switchToNext() {
        let sources = InputSource.selectableKeyboardSources()
        guard let id = Self.nextID(after: InputSource.current.id, in: sources.map(\.id)),
              let source = sources.first(where: { $0.id == id }) else { return }
        source.select()
    }

    /// System Settings ▸ Keyboard ▸ "Press 🌐 key to": 0 Do Nothing, 1 Change Input Source,
    /// 2 Show Emoji & Symbols, 3 Start Dictation; nil until the user first changes it.
    static func globeUsageType() -> Int? {
        let domain = "com.apple.HIToolbox" as CFString
        CFPreferencesAppSynchronize(domain) // pick up a change made in System Settings
        return CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, domain) as? Int
    }

    /// Whether KeyFlag should handle 🌐: only while macOS would switch input sources with it
    /// (also the setting's value while it's unset), and only when there's a layout to switch to.
    nonisolated static func globeChangesInputSource(usageType: Int?, layoutCount: Int) -> Bool {
        globeSetToChangeInputSource(usageType) && layoutCount > 1
    }

    nonisolated static func globeSetToChangeInputSource(_ usageType: Int?) -> Bool {
        (usageType ?? 1) == 1
    }

    /// The layout after the current one, in the order KeyFlag's menu lists them, wrapping around.
    nonisolated static func nextID(after current: String?, in ids: [String]) -> String? {
        guard ids.count > 1 else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        return ids[(index + 1) % ids.count]
    }
}

private func globeKeyTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    let passed = Unmanaged.passUnretained(event)
    guard let userInfo else { return passed }
    let switcher = Unmanaged<GlobeKeySwitcher>.fromOpaque(userInfo).takeUnretainedValue()
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    let flags = event.flags
    // The tap's run loop source is on the main run loop.
    let swallow = MainActor.assumeIsolated {
        switcher.shouldSwallow(type: type, keyCode: keyCode, flags: flags, isRepeat: isRepeat)
    }
    return swallow ? nil : passed
}
