import AppKit
import Carbon

/// A key with modifiers, used as a global shortcut. Modifiers are Cocoa flags limited to
/// ⌃ ⌥ ⇧ ⌘ and 🌐 (`.function`). Shortcuts with 🌐 can't go through Carbon hot keys, which
/// don't know the key; `GlobeKeySwitcher` catches them with its event tap.
public struct Shortcut: Equatable, Hashable, Sendable {
    public let keyCode: UInt16
    public let modifiers: NSEvent.ModifierFlags

    public static let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command, .function]

    public init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        var modifiers = modifiers.intersection(Self.relevantModifiers)
        // These keys report 🌐 whether or not it's held, so it can't be part of their shortcut.
        if Self.keysReportingGlobe.contains(keyCode) { modifiers.remove(.function) }
        self.modifiers = modifiers
    }

    /// Whether the shortcut uses 🌐, so the event tap handles it instead of a Carbon hot key.
    public var usesGlobe: Bool { modifiers.contains(.function) }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(keyCode)
        hasher.combine(modifiers.rawValue)
    }

    // MARK: - Storage

    init?(plist: [String: Int]) {
        guard let keyCode = plist["keyCode"], let modifiers = plist["modifiers"],
              (0...0xFFFF).contains(keyCode), modifiers >= 0 else { return nil }
        self.init(keyCode: UInt16(keyCode), modifiers: NSEvent.ModifierFlags(rawValue: UInt(modifiers)))
    }

    var plist: [String: Int] {
        ["keyCode": Int(keyCode), "modifiers": Int(modifiers.rawValue)]
    }

    // MARK: - Validity

    /// Function keys work on their own; anything else needs ⌃, ⌥, ⌘ or 🌐 (⇧ alone would take
    /// over capital letters). 🌐 with a letter macOS uses itself, such as 🌐F, isn't allowed.
    public var isValid: Bool {
        if usesGlobe { return !Self.isReservedGlobeKey(Self.keyName(keyCode)) }
        if Self.functionKeyCodes.contains(keyCode) { return true }
        return !modifiers.intersection([.control, .option, .command]).isEmpty
    }

    /// Keys whose events carry the 🌐 flag even without 🌐: arrows, F-keys, Home, End, Page
    /// Up/Down, Forward Delete and Help. macOS also uses 🌐 with most of them (🌐← is Home).
    nonisolated static let keysReportingGlobe: Set<UInt16> = functionKeyCodes.union([
        UInt16(kVK_LeftArrow), UInt16(kVK_RightArrow), UInt16(kVK_UpArrow), UInt16(kVK_DownArrow),
        UInt16(kVK_Home), UInt16(kVK_End), UInt16(kVK_PageUp), UInt16(kVK_PageDown),
        UInt16(kVK_ForwardDelete), UInt16(kVK_Help),
    ])

    /// Letters macOS uses with 🌐 (with or without other modifiers): 🌐A Dock (⇧🌐A Apps),
    /// 🌐C Control Center, 🌐D Dictation, 🌐E Emoji & Symbols, 🌐F full screen, 🌐H desktop,
    /// 🌐M menu bar, 🌐N Notification Center, 🌐Q Quick Note. Matched by the letter the key types,
    /// as macOS does, so it holds on AZERTY and QWERTZ too. 🌐⌫ (forward delete) is also taken.
    nonisolated static func isReservedGlobeKey(_ keyName: String) -> Bool {
        ["A", "C", "D", "E", "F", "H", "M", "N", "Q", "⌫"].contains(keyName)
    }

    nonisolated static let functionKeyCodes: Set<UInt16> = [
        UInt16(kVK_F1), UInt16(kVK_F2), UInt16(kVK_F3), UInt16(kVK_F4), UInt16(kVK_F5), UInt16(kVK_F6),
        UInt16(kVK_F7), UInt16(kVK_F8), UInt16(kVK_F9), UInt16(kVK_F10), UInt16(kVK_F11), UInt16(kVK_F12),
        UInt16(kVK_F13), UInt16(kVK_F14), UInt16(kVK_F15), UInt16(kVK_F16), UInt16(kVK_F17), UInt16(kVK_F18),
        UInt16(kVK_F19), UInt16(kVK_F20),
    ]

    // MARK: - Display

    /// "⌃⌥1", "⌘F5", "🌐1": modifiers in the order macOS menus use, then the key.
    public var displayString: String {
        Self.modifierSymbols(modifiers) + Self.keyName(keyCode)
    }

    nonisolated static func modifierSymbols(_ modifiers: NSEvent.ModifierFlags) -> String {
        var result = ""
        if modifiers.contains(.function) { result += "🌐" }
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        return result
    }

    nonisolated static let specialKeyNames: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Help: "Help",
        kVK_ANSI_KeypadEnter: "⌤", kVK_ANSI_KeypadClear: "⌧",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18",
        kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// Digit-row keys show their digit: Czech, French and other layouts type ě, & or é
    /// there unshifted, but every layout's keycap carries the digit.
    nonisolated static let digitKeyNames: [Int: String] = [
        kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4", kVK_ANSI_5: "5",
        kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9", kVK_ANSI_0: "0",
    ]

    /// The key's name: a symbol for special keys, the digit for digit-row keys, otherwise the
    /// character it types on the user's Latin layout (so ⌃⌥Z shows Z on QWERTZ too), shifted
    /// if the unshifted one isn't ASCII.
    static func keyName(_ keyCode: UInt16) -> String {
        if let name = specialKeyNames[Int(keyCode)] ?? digitKeyNames[Int(keyCode)] { return name }
        let plain = character(for: keyCode, shift: false)
        if let plain, !plain.isEmpty, plain.allSatisfy(\.isASCII) { return plain.uppercased() }
        if let shifted = character(for: keyCode, shift: true), !shifted.isEmpty, shifted.allSatisfy(\.isASCII) {
            return shifted
        }
        if let plain, !plain.isEmpty { return plain.uppercased() }
        return "Key \(keyCode)"
    }

    private static func character(for keyCode: UInt16, shift: Bool) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let dataPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(dataPointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            var deadKeys: UInt32 = 0
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay),
                                        shift ? UInt32(shiftKey >> 8) & 0xFF : 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return nil }
            return String(utf16CodeUnits: chars, count: length)
        }
    }

    // MARK: - Carbon

    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if modifiers.contains(.command) { result |= UInt32(cmdKey) }
        if modifiers.contains(.shift) { result |= UInt32(shiftKey) }
        if modifiers.contains(.option) { result |= UInt32(optionKey) }
        if modifiers.contains(.control) { result |= UInt32(controlKey) }
        return result
    }
}

/// Global hot keys through Carbon's RegisterEventHotKey, which needs no Accessibility access
/// and swallows the key so the frontmost app doesn't also get it.
@MainActor
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var handlerInstalled = false
    private static let signature: OSType = 0x4B46_4C47 // "KFLG"

    /// Registers a shortcut; false if the system refused it (another app may own it).
    @discardableResult
    func register(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void) -> Bool {
        installHandler()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers,
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[id] = ref
        actions[id] = action
        return true
    }

    func unregisterAll() {
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actions.removeAll()
    }

    fileprivate func fire(_ id: UInt32) {
        actions[id]?()
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, hotKeyID.signature == HotKeyCenter.signature else { return OSStatus(eventNotHandledErr) }
            let id = hotKeyID.id
            // Carbon delivers hot keys on the main thread's event loop.
            MainActor.assumeIsolated { HotKeyCenter.shared.fire(id) }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
