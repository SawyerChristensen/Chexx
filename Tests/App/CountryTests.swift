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

    /// A name ends in its flag, after a space; a player with no flag, or who chose none, is their
    /// name alone.
    func testANameEndsInItsFlag() {
        XCTAssertEqual(Country.name("Sam", withFlagOf: "NZ"), "Sam 🇳🇿")
        XCTAssertEqual(Country.name("Sam", withFlagOf: ""), "Sam")
        XCTAssertEqual(Country.name("Sam", withFlagOf: Country.noFlag.code), "Sam")
    }

    /// The game-over card takes the flag off again: the name, and the flag on its own.
    func testANameSplitsFromItsFlag() {
        XCTAssertEqual(Country.split("Sam 🇳🇿").name, "Sam")
        XCTAssertEqual(Country.split("Sam 🇳🇿").flag, "🇳🇿")
        XCTAssertEqual(Country.split("Sawyolo The Great 🇺🇸").name, "Sawyolo The Great")
        XCTAssertEqual(Country.split("Sam").name, "Sam")
        XCTAssertNil(Country.split("Sam").flag)
        XCTAssertNil(Country.split("Sam🇳🇿").flag, "no space, so the flag is part of the name")
        XCTAssertNil(Country.split(" 🇳🇿").flag, "a flag alone is all there is to the name")
        XCTAssertNil(Country.split("Sam 😀").flag)
    }

    func testTheDevicesRegionNamesItsCountry() {
        XCTAssertEqual(Country.ofDevice(Locale(identifier: "en_NZ"))?.code, "NZ")
        // The language says nothing of the country: only the region does.
        XCTAssertEqual(Country.ofDevice(Locale(identifier: "en_PL"))?.code, "PL")
        // A region that is no one country, and none at all.
        XCTAssertNil(Country.ofDevice(Locale(identifier: "es_419")))
        XCTAssertNil(Country.ofDevice(Locale(identifier: "eo")))
    }

    func testThePickerListsThemByName() {
        let names = Country.sortedByName.map(\.localizedName)
        XCTAssertEqual(names, names.sorted())
        XCTAssertEqual(Country.sortedByName.count, Country.all.count)
    }
}
