import AppKit
import ApplicationServices
import CoreText

public enum Accessibility {
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that sends the user to Privacy & Security > Accessibility.
    public static func requestTrust() {
        // The value of kAXTrustedCheckOptionPrompt, which Swift 6 treats as mutable global state.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

/// Decides whether the pointer is over a text input, using the Accessibility API.
@MainActor
public enum TextFieldDetector {
    nonisolated static let textRoles: Set<String> = [
        kAXTextFieldRole,
        kAXTextAreaRole,
        kAXComboBoxRole,
    ]

    /// Pure classification, separated out so it can be unit tested.
    nonisolated public static func isTextInput(role: String?, subrole: String?, hasEditableAncestor: Bool) -> Bool {
        if let role, textRoles.contains(role) { return true }
        if subrole == "AXSearchField" { return true }
        // Web content (contenteditable, rich editors) reports AXEditableAncestor.
        return hasEditableAncestor
    }

    public static func isTextElementUnderMouse() -> Bool {
        textElementUnderMouse() != nil
    }

    /// The text input under the pointer, or nil when there is none.
    public static func textElementUnderMouse() -> AXUIElement? {
        guard let element = elementAtMouse() else { return nil }
        return isTextInput(element) || isInMonacoEditor(element) ? element : nil
    }

    /// The bundle ID of the app an element belongs to.
    public static func bundleID(of element: AXUIElement) -> String? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }

    /// Whether the focused element is a password field, or nil if the app didn't answer in
    /// time (Safari sometimes misses the short timeout while a page is busy). Native secure
    /// fields and web password inputs (Safari, Chromium, Firefox) report the
    /// AXSecureTextField subrole.
    public static func isFocusedElementSecure() -> Bool? {
        guard let element = focusedElementOfFrontmostApp() else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.1)
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
        case .success:
            return isSecure(role: attribute(element, kAXRoleAttribute) as? String, subrole: subrole as? String)
        case .noValue, .attributeUnsupported:
            return false
        default:
            return nil
        }
    }

    /// The focused element, asked of the frontmost app. The system-wide query fails
    /// (kAXErrorCannotComplete) in Safari and Chrome while the app's own one answers.
    private static func focusedElementOfFrontmostApp() -> AXUIElement? {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.1)
            if let focused = attribute(app, kAXFocusedUIElementAttribute) {
                return (focused as! AXUIElement)
            }
        }
        return attribute(systemWide, kAXFocusedUIElementAttribute).map { $0 as! AXUIElement }
    }

    nonisolated static func isSecure(role: String?, subrole: String?) -> Bool {
        subrole == kAXSecureTextFieldSubrole
    }

    /// How many levels above the element under the pointer to look for a Monaco editor. Its
    /// text lines sit two levels below the editor group.
    nonisolated static let monacoSearchDepth = 4

    /// Monaco (VS Code, Cursor and other editors built on it) draws its code in plain groups
    /// and takes typing through a hidden element, so nothing under the pointer looks editable.
    /// Chromium reports the HTML classes, and the editor's own group has `monaco-editor`.
    nonisolated static func isMonacoEditor(classList: [String]) -> Bool {
        classList.contains("monaco-editor")
    }

    private static func isInMonacoEditor(_ element: AXUIElement) -> Bool {
        // Only Chromium content has class lists; elsewhere this stops after one query.
        var current = element
        for _ in 0...monacoSearchDepth {
            guard let classList = attribute(current, "AXDOMClassList") as? [String] else { return false }
            if isMonacoEditor(classList: classList) { return true }
            guard let parent = attribute(current, kAXParentAttribute) else { return false }
            current = parent as! AXUIElement
        }
        return false
    }

    public static func isFocusedElementTextInput() -> Bool {
        guard let focused = attribute(systemWide, kAXFocusedUIElementAttribute) else { return false }
        return isTextInput(focused as! AXUIElement)
    }

    /// The focused text input and its caret in screen coordinates (y up), or nil when
    /// nothing editable has focus or the app doesn't report where its caret is.
    public static func focusedCaret() -> (element: AXUIElement, rect: NSRect)? {
        guard let focusedValue = attribute(systemWide, kAXFocusedUIElementAttribute) else { return nil }
        let focused = focusedValue as! AXUIElement
        guard let rect = caretRect(in: focused) else { return nil }
        return (focused, rect)
    }

    private static func caretRect(in focused: AXUIElement) -> NSRect? {
        guard isTextInput(focused) else { return nil }
        return rangeCaretRect(in: focused) ?? textMarkerCaretRect(in: focused)
    }

    /// The caret from the bounds of the characters next to it, which most apps support.
    private static func rangeCaretRect(in focused: AXUIElement) -> NSRect? {
        guard let rangeValue = attribute(focused, kAXSelectedTextRangeAttribute),
              CFGetTypeID(rangeValue) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range) else { return nil }

        // The character before the caret, whose trailing edge is where the caret is, is the
        // most reliable: some apps (TextEdit) report an empty range a line too high.
        // After a line break that character is on the line above, so use the one after.
        // In right-to-left text (Hebrew, Arabic) a character's trailing edge is its left one;
        // spaces and punctuation take the direction of the current layout.
        let layoutIsRTL = InputSource.current.isRightToLeft
        if range.location > 0, !endsLine(at: range.location - 1, in: focused),
           let rect = bounds(of: CFRange(location: range.location - 1, length: 1), in: focused) {
            let rtl = isRightToLeft(string(at: range.location - 1, in: focused), layoutIsRTL: layoutIsRTL)
            return NSRect(x: rtl ? rect.minX : rect.maxX, y: rect.minY, width: 1, height: rect.height)
        }
        if let rect = bounds(of: CFRange(location: range.location, length: 1), in: focused), rect.width > 0 {
            let rtl = isRightToLeft(string(at: range.location, in: focused), layoutIsRTL: layoutIsRTL)
            return NSRect(x: rtl ? rect.maxX : rect.minX, y: rect.minY, width: 1, height: rect.height)
        }
        if var rect = bounds(of: CFRange(location: range.location, length: 0), in: focused) {
            // Right after a line break at the end of the text, TextEdit reports the empty
            // range on the line of the break; the caret is on the line below it.
            if range.location > 0, endsLine(at: range.location - 1, in: focused),
               let lineBreak = bounds(of: CFRange(location: range.location - 1, length: 1), in: focused),
               rect.minY >= lineBreak.minY - 0.5 {
                rect.origin.y = lineBreak.minY - lineBreak.height
                rect.size.height = lineBreak.height
            }
            return NSRect(x: rect.minX, y: rect.minY, width: max(rect.width, 1), height: rect.height)
        }
        return nil
    }

    /// The caret from the selection's text markers, which Chromium and WebKit report even where
    /// character bounds fail, such as VS Code's editor in screen reader mode.
    private static func textMarkerCaretRect(in focused: AXUIElement) -> NSRect? {
        let characterCount = attribute(focused, kAXNumberOfCharactersAttribute) as? Int
        let classList = attribute(focused, "AXDOMClassList") as? [String] ?? []
        guard !isMonacoHiddenInput(classList: classList, characterCount: characterCount),
              let markers = attribute(focused, "AXSelectedTextMarkerRange") else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(focused, "AXBoundsForTextMarkerRange" as CFString,
                                                         markers, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect),
              let primary = NSScreen.screens.first,
              let converted = cocoaRect(fromAX: rect, primaryScreenHeight: primary.frame.maxY,
                                        screens: NSScreen.screens.map(\.frame)) else { return nil }
        return NSRect(x: converted.minX, y: converted.minY, width: 1, height: converted.height)
    }

    /// Monaco's input element outside screen reader mode: empty, and kept at the start of the
    /// caret's line whatever the column, so its position would put the flag over the text.
    nonisolated static func isMonacoHiddenInput(classList: [String], characterCount: Int?) -> Bool {
        let isMonacoInput = classList.contains("native-edit-context") || classList.contains("inputarea")
        return isMonacoInput && (characterCount ?? 0) == 0
    }

    /// Whether the character at `index` is a line break (so the caret after it starts a new line).
    private static func endsLine(at index: Int, in element: AXUIElement) -> Bool {
        guard let string = string(at: index, in: element) else { return false }
        return string.unicodeScalars.allSatisfy(CharacterSet.newlines.contains)
    }

    /// The text of the one character (UTF-16 unit) at `index`, or nil if the app won't say.
    private static func string(at index: Int, in element: AXUIElement) -> String? {
        var range = CFRange(location: index, length: 1)
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &value) == .success else { return nil }
        return value as? String
    }

    /// Whether `string` is laid out right to left. Characters with no direction of their own
    /// (spaces, punctuation) or unknown text follow `layoutIsRTL`.
    nonisolated static func isRightToLeft(_ string: String?, layoutIsRTL: Bool) -> Bool {
        guard let string, !string.isEmpty else { return layoutIsRTL }
        // Lay it out in both paragraph directions: a strong character comes out the same in both.
        let inLTR = runsRightToLeft(string, base: .leftToRight)
        let inRTL = runsRightToLeft(string, base: .rightToLeft)
        return inLTR == inRTL ? inLTR : layoutIsRTL
    }

    private nonisolated static func runsRightToLeft(_ string: String, base: CTWritingDirection) -> Bool {
        var direction = base
        let style = withUnsafeBytes(of: &direction) { bytes -> CTParagraphStyle in
            var setting = CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: bytes.count,
                                                  value: bytes.baseAddress!)
            return CTParagraphStyleCreate(&setting, 1)
        }
        let text = NSAttributedString(string: string,
                                      attributes: [NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style])
        let line = CTLineCreateWithAttributedString(text)
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        return runs.contains { CTRunGetStatus($0).contains(.rightToLeft) }
    }

    /// The on-screen bounds of a text range, converted to screen coordinates (y up).
    private static func bounds(of range: CFRange, in element: AXUIElement) -> NSRect? {
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                         parameter, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect),
              !isWholeElement(rect, frame: frame(of: element)),
              let primary = NSScreen.screens.first else { return nil }
        return cocoaRect(fromAX: rect, primaryScreenHeight: primary.frame.maxY,
                         screens: NSScreen.screens.map(\.frame))
    }

    /// Whether a text range's bounds are just the element's own frame. Excel's cell editor
    /// answers that for every range, which says nothing about where the caret is.
    nonisolated static func isWholeElement(_ rect: CGRect, frame: CGRect?) -> Bool {
        guard let frame else { return false }
        return abs(rect.minX - frame.minX) < 0.5 && abs(rect.minY - frame.minY) < 0.5
            && abs(rect.width - frame.width) < 0.5 && abs(rect.height - frame.height) < 0.5
    }

    /// The element's frame in AX coordinates, or nil if it doesn't report one.
    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let value = attribute(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    /// Converts an AX rectangle (top-left origin on the primary screen) to screen
    /// coordinates, rejecting the empty or off-screen rectangles some apps report.
    nonisolated static func cocoaRect(fromAX rect: CGRect, primaryScreenHeight: CGFloat, screens: [NSRect]) -> NSRect? {
        guard rect.height > 0, rect.origin != .zero || rect.width > 0 else { return nil }
        let converted = NSRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
        let probe = NSPoint(x: converted.minX, y: converted.midY)
        guard screens.contains(where: { NSMouseInRect(probe, $0, false) }) else { return nil }
        return converted
    }

    // MARK: - Accessibility queries

    private static let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        // Don't stall on apps that are slow to answer.
        AXUIElementSetMessagingTimeout(element, 0.1)
        return element
    }()

    static func elementAtMouse() -> AXUIElement? {
        // AX uses top-left origin coordinates relative to the primary screen.
        guard let primary = NSScreen.screens.first else { return nil }
        let mouse = NSEvent.mouseLocation
        var element: AXUIElement?
        let error = AXUIElementCopyElementAtPosition(systemWide, Float(mouse.x), Float(primary.frame.maxY - mouse.y), &element)
        return error == .success ? element : nil
    }

    static func isTextInput(_ element: AXUIElement) -> Bool {
        isTextInput(
            role: attribute(element, kAXRoleAttribute) as? String,
            subrole: attribute(element, kAXSubroleAttribute) as? String,
            hasEditableAncestor: attribute(element, "AXEditableAncestor") != nil
        )
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
