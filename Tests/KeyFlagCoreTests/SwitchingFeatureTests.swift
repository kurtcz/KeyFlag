import AppKit
import Carbon
import Testing
@testable import KeyFlagCore

struct ModifierTapDetectorTests {
    let rightShift = ModifierTapKey.rightShift.deviceMask
    let leftCommand = ModifierTapKey.leftCommand.deviceMask

    @Test func quickPressAndReleaseIsATap() {
        var detector = ModifierTapDetector()
        #expect(detector.flagsChanged(deviceFlags: rightShift, at: 1.0) == nil)
        #expect(detector.flagsChanged(deviceFlags: 0, at: 1.1) == .rightShift)
    }

    @Test func holdIsNotATap() {
        var detector = ModifierTapDetector()
        _ = detector.flagsChanged(deviceFlags: rightShift, at: 1.0)
        #expect(detector.flagsChanged(deviceFlags: 0, at: 2.0) == nil)
    }

    @Test func keyInBetweenCancels() {
        var detector = ModifierTapDetector()
        _ = detector.flagsChanged(deviceFlags: rightShift, at: 1.0)
        detector.otherInput()
        #expect(detector.flagsChanged(deviceFlags: 0, at: 1.1) == nil)
    }

    @Test func chordIsNotATap() {
        var detector = ModifierTapDetector()
        _ = detector.flagsChanged(deviceFlags: rightShift, at: 1.0)
        _ = detector.flagsChanged(deviceFlags: rightShift | leftCommand, at: 1.05)
        _ = detector.flagsChanged(deviceFlags: rightShift, at: 1.1)
        #expect(detector.flagsChanged(deviceFlags: 0, at: 1.15) == nil)
        // The next clean tap still works.
        _ = detector.flagsChanged(deviceFlags: leftCommand, at: 2.0)
        #expect(detector.flagsChanged(deviceFlags: 0, at: 2.1) == .leftCommand)
    }

    @Test func ignoresDeviceIndependentBits() {
        var detector = ModifierTapDetector()
        let shiftDown = UInt(CGEventFlags.maskShift.rawValue) | rightShift
        _ = detector.flagsChanged(deviceFlags: shiftDown | UInt(CGEventFlags.maskAlphaShift.rawValue), at: 1.0)
        #expect(detector.flagsChanged(deviceFlags: UInt(CGEventFlags.maskAlphaShift.rawValue), at: 1.1) == .rightShift)
    }
}

struct ShortcutTests {
    @Test func roundTripsThroughPlist() {
        let shortcut = Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.control, .option, .capsLock])
        #expect(shortcut.modifiers == [.control, .option])
        #expect(Shortcut(plist: shortcut.plist) == shortcut)
        #expect(Shortcut(plist: ["keyCode": 1]) == nil)
    }

    @Test func validity() {
        #expect(Shortcut(keyCode: UInt16(kVK_F5), modifiers: []).isValid)
        #expect(!Shortcut(keyCode: UInt16(kVK_ANSI_A), modifiers: []).isValid)
        #expect(!Shortcut(keyCode: UInt16(kVK_ANSI_A), modifiers: [.shift]).isValid)
        #expect(Shortcut(keyCode: UInt16(kVK_ANSI_A), modifiers: [.shift, .command]).isValid)
    }

    @Test func displayString() {
        #expect(Shortcut.modifierSymbols([.command, .shift, .control, .option]) == "⌃⌥⇧⌘")
        #expect(Shortcut(keyCode: UInt16(kVK_Space), modifiers: [.control]).displayString == "⌃Space")
        #expect(Shortcut(keyCode: UInt16(kVK_F12), modifiers: []).displayString == "F12")
        // The current layout here may be Czech, which types + on this key.
        #expect(Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.control, .option, .command]).displayString == "⌃⌥⌘1")
    }

    @Test func carbonModifiers() {
        let shortcut = Shortcut(keyCode: 0, modifiers: [.command, .option])
        #expect(shortcut.carbonModifiers == UInt32(cmdKey | optionKey))
    }
}

struct SwitchAssignmentTests {
    let a = Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.control])
    let b = Shortcut(keyCode: UInt16(kVK_ANSI_2), modifiers: [.control])

    @Test func shortcutMovesToNewTarget() {
        let result = LayoutShortcutsWindow.assigning(a, to: "cz", in: ["us": a, "de": b])
        #expect(result == ["cz": a, "de": b])
        #expect(LayoutShortcutsWindow.assigning(nil, to: "de", in: result) == ["cz": a])
    }

    @Test func tapKeyMovesToNewTarget() {
        let taps: [ModifierTapKey: String] = [.rightShift: "us", .leftShift: "cz"]
        #expect(LayoutShortcutsWindow.assigning(.rightShift, to: "cz", in: taps) == [.rightShift: "cz"])
        #expect(LayoutShortcutsWindow.assigning(nil, to: "us", in: taps) == [.leftShift: "cz"])
    }

    @Test func previousLayoutHistory() {
        #expect(LayoutSwitcher.nextPrevious(old: "us", new: "cz", previous: nil) == "us")
        #expect(LayoutSwitcher.nextPrevious(old: nil, new: "cz", previous: "de") == "de")
        #expect(LayoutSwitcher.previousTarget(previous: "us", current: "cz", enabled: ["cz", "us"]) == "us")
        // Before any switch, or if the previous layout was removed: the first other layout.
        #expect(LayoutSwitcher.previousTarget(previous: nil, current: "cz", enabled: ["cz", "de"]) == "de")
        #expect(LayoutSwitcher.previousTarget(previous: "fr", current: "cz", enabled: ["cz", "de"]) == "de")
        #expect(LayoutSwitcher.previousTarget(previous: nil, current: "cz", enabled: ["cz"]) == nil)
    }
}

struct PasswordAndExclusionTests {
    @Test func restoresOnlyWhileStillOnPasswordLayout() {
        #expect(PasswordFieldSwitcher.shouldRestore(current: "us", target: "us", restore: "cz"))
        #expect(!PasswordFieldSwitcher.shouldRestore(current: "de", target: "us", restore: "cz"))
        #expect(!PasswordFieldSwitcher.shouldRestore(current: "us", target: "us", restore: "us"))
    }

    @Test func secureSubrole() {
        #expect(TextFieldDetector.isSecure(role: kAXTextFieldRole, subrole: kAXSecureTextFieldSubrole))
        #expect(!TextFieldDetector.isSecure(role: kAXTextFieldRole, subrole: nil))
    }

    @Test func addingExcludedAppsSkipsDuplicates() {
        #expect(ExcludedApps.adding(["b", "a", "c"], to: ["a"]) == ["a", "b", "c"])
    }
}

@MainActor
struct SwitchingSettingsTests {
    let settings = Settings(defaults: UserDefaults(suiteName: "KeyFlagTests.\(UUID().uuidString)")!,
                            notificationCenter: NotificationCenter())

    @Test func persistsNewSettings() {
        #expect(settings.excludedApps.isEmpty)
        #expect(settings.passwordLayoutID == nil)
        settings.excludedApps = ["com.apple.Terminal"]
        #expect(settings.isExcluded(bundleID: "com.apple.Terminal"))
        #expect(!settings.isExcluded(bundleID: nil))

        let shortcut = Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.control, .option])
        settings.layoutShortcuts = [SwitchTarget.previousID: shortcut]
        #expect(settings.layoutShortcuts == [SwitchTarget.previousID: shortcut])

        settings.modifierTaps = [.rightShift: "com.apple.keylayout.US"]
        #expect(settings.modifierTaps == [.rightShift: "com.apple.keylayout.US"])

        settings.passwordLayoutID = "com.apple.keylayout.US"
        #expect(settings.passwordLayoutID == "com.apple.keylayout.US")
        settings.passwordLayoutID = nil
        #expect(settings.passwordLayoutID == nil)
    }
}

struct GlobeShortcutTests {
    @Test func globeIsKeptAsAModifier() {
        let shortcut = Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.function])
        #expect(shortcut.usesGlobe)
        #expect(shortcut.isValid)
        #expect(shortcut.displayString == "🌐1")
        #expect(Shortcut(plist: shortcut.plist) == shortcut)
        #expect(Shortcut(keyCode: UInt16(kVK_ANSI_1), modifiers: [.function, .option]).displayString == "🌐⌥1")
    }

    @Test func keysThatAlwaysReportGlobeDropIt() {
        let f5 = Shortcut(keyCode: UInt16(kVK_F5), modifiers: [.function])
        #expect(!f5.usesGlobe)
        #expect(f5 == Shortcut(keyCode: UInt16(kVK_F5), modifiers: []))
        let left = Shortcut(keyCode: UInt16(kVK_LeftArrow), modifiers: [.function, .option])
        #expect(left.modifiers == [.option])
    }

    @Test func keysMacOSUsesWithGlobeAreRefused() {
        for name in ["A", "C", "D", "E", "F", "H", "M", "N", "Q", "⌫"] {
            #expect(Shortcut.isReservedGlobeKey(name))
        }
        for name in ["1", "0", "B", "Z", "Space"] {
            #expect(!Shortcut.isReservedGlobeKey(name))
        }
        #expect(!Shortcut(keyCode: UInt16(kVK_Delete), modifiers: [.function]).isValid)
    }
}

struct GlobeKeyDetectorTests {
    let globe = GlobeKeyDetector.keyCode
    let f: Int64 = 3

    @Test func pressOnItsOwnSwitches() {
        var detector = GlobeKeyDetector()
        #expect(detector.keyDown(keyCode: globe, isRepeat: false) == .swallow)
        #expect(detector.keyUp(keyCode: globe) == .swallowAndSwitch)
    }

    @Test func holdWithRepeatsSwitchesOnce() {
        var detector = GlobeKeyDetector()
        _ = detector.keyDown(keyCode: globe, isRepeat: false)
        #expect(detector.keyDown(keyCode: globe, isRepeat: true) == .swallow)
        #expect(detector.keyDown(keyCode: globe, isRepeat: true) == .swallow)
        #expect(detector.keyUp(keyCode: globe) == .swallowAndSwitch)
    }

    @Test func withAnotherKeyIsAShortcut() {
        var detector = GlobeKeyDetector()
        _ = detector.keyDown(keyCode: globe, isRepeat: false)
        #expect(detector.keyDown(keyCode: f, isRepeat: false) == .pass)
        #expect(detector.keyUp(keyCode: f) == .pass)
        #expect(detector.keyUp(keyCode: globe) == .swallow)
        // The next press on its own switches again.
        _ = detector.keyDown(keyCode: globe, isRepeat: false)
        #expect(detector.keyUp(keyCode: globe) == .swallowAndSwitch)
    }

    @Test func otherKeysPassThrough() {
        var detector = GlobeKeyDetector()
        #expect(detector.keyDown(keyCode: f, isRepeat: false) == .pass)
        #expect(detector.keyUp(keyCode: f) == .pass)
    }

    @Test func releaseWithoutPressDoesNotSwitch() {
        var detector = GlobeKeyDetector()
        #expect(detector.keyUp(keyCode: globe) == .swallow)
    }

    @Test func handlesGlobeOnlyWhenItChangesInputSource() {
        #expect(GlobeKeySwitcher.globeChangesInputSource(usageType: 1, layoutCount: 2))
        #expect(GlobeKeySwitcher.globeChangesInputSource(usageType: nil, layoutCount: 2))
        #expect(!GlobeKeySwitcher.globeChangesInputSource(usageType: 0, layoutCount: 2))
        #expect(!GlobeKeySwitcher.globeChangesInputSource(usageType: 2, layoutCount: 2))
        #expect(!GlobeKeySwitcher.globeChangesInputSource(usageType: 3, layoutCount: 2))
        #expect(!GlobeKeySwitcher.globeChangesInputSource(usageType: 1, layoutCount: 1))
        #expect(GlobeKeySwitcher.globeSetToChangeInputSource(nil))
        #expect(!GlobeKeySwitcher.globeSetToChangeInputSource(2))
    }

    @Test func nextCyclesAndWraps() {
        let ids = ["a", "b", "c"]
        #expect(GlobeKeySwitcher.nextID(after: "a", in: ids) == "b")
        #expect(GlobeKeySwitcher.nextID(after: "c", in: ids) == "a")
        #expect(GlobeKeySwitcher.nextID(after: "x", in: ids) == "a")
        #expect(GlobeKeySwitcher.nextID(after: "a", in: ["a"]) == nil)
    }
}
