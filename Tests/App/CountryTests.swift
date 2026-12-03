import XCTest
@testable import HexChess

/// The countries a player can represent, read from `Countries.json` in the app.
@MainActor
final class CountryTests: XCTestCase {

    /// The 224 that 1.x listed in code, so nobody's chosen country has gone missing.
    func testTheAppCarriesEveryCountry1xOffered() {
        XCTAssertEqual(Country.all.count, 224)
        XCTAssertEqual(Set(Country.all.map(\.code)).count, 224, "a country is listed twice")
        for code in ["US", "DE", "FR", "GB", "JP", "BR", "IN", "CN", "VA", "EH"] {
            XCTAssertNotNil(Country.withCode(code), "no \(code)")
        }
    }

    func testEveryCountryHasAFlagAndAName() {
        for country in Country.all {
            XCTAssertEqual(country.emoji.unicodeScalars.count, 2, country.code)
            XCTAssertNotEqual(country.localizedName, country.code, "the system has no name for \(country.code)")
        }
        XCTAssertEqual(Country.withCode("US")?.emoji, "🇺🇸")
    }

    func testThePickerListsThemByName() {
        let names = Country.sortedByName.map(\.localizedName)
        XCTAssertEqual(names, names.sorted())
        XCTAssertEqual(Country.sortedByName.count, Country.all.count)
    }
}
