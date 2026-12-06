import AppKit

/// A small mark on a flag that tells a layout apart from another enabled layout showing the
/// same flag, like the "PC" corner on the old Mac OS X British – PC icon. Only layouts that
/// clash get one: with U.S. and U.S. International – PC both enabled, the second shows "PC";
/// with only one of them, neither does, unless Always Show Variant Mark is on.
public enum VariantMark: Hashable, Sendable {
    /// Text in a pill at the bottom right: `full` from `minFullHeight` up, `short` in the menu bar.
    case label(full: String, short: String)
    /// A small second flag in the corner (Swiss French → France).
    case cornerFlag(String)

    /// What the mark logic needs to know about an enabled layout.
    struct Layout: Equatable {
        let id: String
        let name: String
        let flag: String
    }

    /// Below this height only the short label fits (the menu bar and pointer flags are 12–16 pt).
    static let minFullHeight: CGFloat = 24

    /// The most of the flag's width a label may cover, so the flag stays recognizable.
    static let maxLabelWidth: CGFloat = 0.55

    private static let layoutPrefix = "com.apple.keylayout."

    /// Layouts whose mark can't be read off a suffix.
    static let specialMarks: [String: VariantMark] = [
        "SwissFrench": .cornerFlag("FR"),
        "SwissGerman": .cornerFlag("DE"),
        // Turkish layouts are known by their first letter key, not by their ID suffixes.
        "Turkish-QWERTY-PC": .label(full: "Q", short: "Q"),
        "Turkish-QWERTY": .label(full: "Q", short: "Q"),
        "Turkish-Standard": .label(full: "F", short: "F"),
        "Turkish": .label(full: "F", short: "F"),
    ]

    /// Apple layout ID endings and their marks, longest first so "Sami-PC" wins over "-PC".
    static let suffixMarks: [(suffix: String, mark: VariantMark)] = [
        ("Sami-PC", .label(full: "SÁ", short: "S")),
        ("-numerical", .label(full: "123", short: "1")),
        ("-DIN-2137", .label(full: "DIN", short: "D")),
        ("-Phonetic", .label(full: "PH", short: "P")),
        ("-Standard", .label(full: "STD", short: "S")),
        // Spelled out: the layouts they vary are QWERTZ, so "QW" would not say what changed.
        ("-QWERTY", .label(full: "QWERTY", short: "Y")),
        ("Extended", .label(full: "EXT", short: "E")),
        ("-ABNT2", .label(full: "ABNT", short: "A")),
        ("-Latin", .label(full: "LAT", short: "L")),
        ("-ISO", .label(full: "ISO", short: "I")),
        ("-CSA", .label(full: "CSA", short: "C")),
        ("-Pro", .label(full: "PRO", short: "P")),
        ("Pro", .label(full: "PRO", short: "P")),
        ("-PC", .label(full: "PC", short: "PC")),
        ("Win", .label(full: "PC", short: "PC")), // RussianWin is "Russian – PC"
    ]

    /// The mark for `layout`, or nil when it is a plain layout (U.S. next to U.S. International
    /// – PC stays unmarked), or when no other enabled layout shows its flag and `always` is off.
    static func mark(for layout: Layout, among enabled: [Layout], always: Bool = false) -> VariantMark? {
        guard always || enabled.contains(where: { $0.flag == layout.flag && $0.id != layout.id }) else { return nil }
        if layout.id.hasPrefix(layoutPrefix) {
            let name = String(layout.id.dropFirst(layoutPrefix.count))
            if let special = specialMarks[name] { return special }
            if let match = suffixMarks.first(where: { name.hasSuffix($0.suffix) }) { return match.mark }
        }
        return nameMark(layout.name)
    }

    /// For layouts the tables don't know (third-party ones, or Apple's future ones): the part
    /// of the display name after the dash, as in "Russian – PC" → "PC". Names without a dash
    /// read as plain layouts and get no mark.
    static func nameMark(_ name: String) -> VariantMark? {
        let separators = [" – ", " — ", " - "]
        guard let range = separators.lazy.compactMap({ name.range(of: $0, options: .backwards) }).first else { return nil }
        let variant = name[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard let first = variant.first else { return nil }
        let full = variant.count <= 4 ? variant : String(variant.prefix(3))
        return .label(full: full.uppercased(), short: String(first).uppercased())
    }

    /// The marks for every clashing layout in `enabled`, keyed by input source ID.
    /// With `always`, every variant gets its mark, clash or not.
    static func marks(for enabled: [Layout], always: Bool = false) -> [String: VariantMark] {
        var result: [String: VariantMark] = [:]
        for layout in enabled {
            if let mark = mark(for: layout, among: enabled, always: always) { result[layout.id] = mark }
        }
        return result
    }

    /// Key for image caches.
    var cacheKey: String {
        switch self {
        case .label(let full, let short): "label:\(full):\(short)"
        case .cornerFlag(let code): "flag:\(code)"
        }
    }

    // MARK: - Drawing

    /// `frames` with the mark drawn on top. Drawn after the wave, so it stays still and sharp
    /// while the flag moves.
    func overlay(_ frames: [NSImage]) -> [NSImage] {
        frames.map { frame in
            let image = NSImage(size: frame.size, flipped: false) { rect in
                frame.draw(in: rect)
                self.draw(in: rect)
                return true
            }
            image.accessibilityDescription = frame.accessibilityDescription
            return image
        }
    }

    private func draw(in rect: NSRect) {
        switch self {
        case .label(let full, let short):
            drawLabel(rect.height >= Self.minFullHeight ? full : short, in: rect)
        case .cornerFlag(let code):
            drawCornerFlag(code, in: rect)
        }
    }

    /// White text on dark blue, the colors of the old "PC" corner, with a light rim so the
    /// pill stands out on dark flags too.
    private func drawLabel(_ text: String, in rect: NSRect) {
        let width: NSFont.Width = text.count > 3 ? .condensed : .standard
        func layout(_ height: CGFloat) -> (font: NSFont, text: NSSize, pill: CGFloat) {
            let font = NSFont.systemFont(ofSize: height * 0.82, weight: .heavy, width: width)
            let size = (text as NSString).size(withAttributes: [.font: font])
            return (font, size, max(height, ceil(size.width) + height * 0.45))
        }
        // A long label ("QWERTY") shrinks, height and all, rather than covering the flag.
        var height = (rect.height * 0.42).rounded()
        let maxWidth = rect.width * Self.maxLabelWidth
        let natural = layout(height)
        if natural.pill > maxWidth { height = max(1, (height * maxWidth / natural.pill).rounded(.down)) }
        let (font, textSize, pillWidth) = layout(height)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let pill = NSRect(x: rect.maxX - pillWidth, y: rect.minY, width: pillWidth, height: height)
        let rim = max(0.5, height * 0.06)
        NSColor(white: 1, alpha: 0.9).setFill()
        NSBezierPath(roundedRect: pill.insetBy(dx: -rim, dy: -rim), xRadius: height * 0.35, yRadius: height * 0.35).fill()
        NSColor(red: 0.09, green: 0.16, blue: 0.40, alpha: 1).setFill()
        NSBezierPath(roundedRect: pill, xRadius: height * 0.3, yRadius: height * 0.3).fill()
        let origin = NSPoint(x: pill.midX - textSize.width / 2, y: pill.midY - textSize.height / 2)
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }

    /// A classic flag half the height, tucked into the bottom-right corner.
    private func drawCornerFlag(_ code: String, in rect: NSRect) {
        let canvasHeight = (rect.height * 0.5 / (1 - 0.2)).rounded()
        guard let mini = FlagArt.image(countryCode: code, style: .classic, height: canvasHeight) else { return }
        let margin = FlagArt.verticalMargin(height: canvasHeight)
        let origin = NSPoint(x: rect.maxX - mini.size.width + 0.5, y: rect.minY - margin + FlagArt.verticalMargin(height: rect.height))
        mini.draw(in: NSRect(origin: origin, size: mini.size))
    }
}
