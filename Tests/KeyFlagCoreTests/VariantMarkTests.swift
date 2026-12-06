import XCTest
@testable import KeyFlagCore

final class VariantMarkTests: XCTestCase {
    private func layout(_ name: String, _ flag: String, displayName: String? = nil) -> VariantMark.Layout {
        VariantMark.Layout(id: "com.apple.keylayout.\(name)", name: displayName ?? name, flag: flag)
    }

    private func marks(_ layouts: [VariantMark.Layout]) -> [String: VariantMark] {
        VariantMark.marks(for: layouts).reduce(into: [:]) {
            $0[String($1.key.dropFirst("com.apple.keylayout.".count))] = $1.value
        }
    }

    func testNoMarkWithoutAClash() {
        XCTAssertEqual(marks([layout("British-PC", "GB"), layout("US", "US"), layout("Czech-QWERTY", "CZ")]), [:])
    }

    func testPlainLayoutStaysUnmarkedAndVariantGetsOne() {
        let result = marks([layout("US", "US"), layout("USInternational-PC", "US"), layout("German", "DE")])
        XCTAssertEqual(result, ["USInternational-PC": .label(full: "PC", short: "PC")])
    }

    func testKnownSuffixes() {
        let result = marks([
            layout("Russian", "RU"), layout("RussianWin", "RU"), layout("Russian-Phonetic", "RU"),
            layout("Spanish", "ES"), layout("Spanish-ISO", "ES"),
            layout("Canadian", "CA"), layout("Canadian-CSA", "CA"),
            layout("Polish", "PL"), layout("PolishPro", "PL"),
            layout("French", "FR"), layout("French-numerical", "FR"),
            layout("Finnish", "FI"), layout("FinnishExtended", "FI"), layout("FinnishSami-PC", "FI"),
        ])
        XCTAssertEqual(result["RussianWin"], .label(full: "PC", short: "PC"))
        XCTAssertEqual(result["Russian-Phonetic"], .label(full: "PH", short: "P"))
        XCTAssertEqual(result["Spanish-ISO"], .label(full: "ISO", short: "I"))
        XCTAssertEqual(result["Canadian-CSA"], .label(full: "CSA", short: "C"))
        XCTAssertEqual(result["PolishPro"], .label(full: "PRO", short: "P"))
        XCTAssertEqual(result["French-numerical"], .label(full: "123", short: "1"))
        XCTAssertEqual(result["FinnishExtended"], .label(full: "EXT", short: "E"))
        XCTAssertEqual(result["FinnishSami-PC"], .label(full: "SÁ", short: "S"), "Sami-PC wins over -PC")
        for plain in ["Russian", "Spanish", "Canadian", "Polish", "French", "Finnish"] {
            XCTAssertNil(result[plain], plain)
        }
    }

    func testQWERTYIsSpelledOutAgainstQWERTZ() {
        let result = marks([layout("Czech", "CZ"), layout("Czech-QWERTY", "CZ")])
        XCTAssertEqual(result["Czech-QWERTY"], .label(full: "QWERTY", short: "Y"))
    }

    func testAlwaysMarksVariantsWithoutAClash() {
        let layouts = [layout("British-PC", "GB"), layout("Czech-QWERTY", "CZ"), layout("US", "US"), layout("German", "DE")]
        let result = VariantMark.marks(for: layouts, always: true).reduce(into: [String: VariantMark]()) {
            $0[String($1.key.dropFirst("com.apple.keylayout.".count))] = $1.value
        }
        XCTAssertEqual(result, [
            "British-PC": .label(full: "PC", short: "PC"),
            "Czech-QWERTY": .label(full: "QWERTY", short: "Y"),
        ], "plain layouts stay unmarked")
        XCTAssertEqual(marks(layouts), [:], "off by default")
    }

    func testTurkishLayoutsShowTheirFirstLetterKey() {
        let result = marks([layout("Turkish-QWERTY-PC", "TR"), layout("Turkish-Standard", "TR")])
        XCTAssertEqual(result["Turkish-QWERTY-PC"], .label(full: "Q", short: "Q"))
        XCTAssertEqual(result["Turkish-Standard"], .label(full: "F", short: "F"))
    }

    func testSwissLayoutsGetACornerFlag() {
        let result = marks([layout("SwissFrench", "CH"), layout("SwissGerman", "CH")])
        XCTAssertEqual(result["SwissFrench"], .cornerFlag("FR"))
        XCTAssertEqual(result["SwissGerman"], .cornerFlag("DE"))
    }

    func testAChosenFlagEndsTheClash() {
        // Swiss German set to show the German flag: no longer shares Switzerland's.
        XCTAssertEqual(marks([layout("SwissFrench", "CH"), layout("SwissGerman", "DE")]), [:])
    }

    func testUnknownLayoutsUseTheirDisplayName() {
        let third = VariantMark.Layout(id: "org.example.keylayout.russian-typo", name: "Russian – Typographic", flag: "RU")
        let result = VariantMark.marks(for: [layout("Russian", "RU"), third])
        XCTAssertEqual(result[third.id], .label(full: "TYP", short: "T"))
        XCTAssertEqual(VariantMark.nameMark("Hebrew - PC"), .label(full: "PC", short: "P"))
        XCTAssertNil(VariantMark.nameMark("Hebrew"))
    }

    @MainActor
    func testOverlayKeepsFrameCountAndSize() {
        let frames = FlagArt.frames(countryCode: "GB", style: .waving, height: 32)!
        let marked = VariantMark.label(full: "PC", short: "PC").overlay(frames)
        XCTAssertEqual(marked.count, frames.count)
        XCTAssertEqual(marked[0].size, frames[0].size)
        XCTAssertNotNil(VariantMark.cornerFlag("FR").overlay([frames[0]])[0].cgImage(forProposedRect: nil, context: nil, hints: nil))
    }
}
