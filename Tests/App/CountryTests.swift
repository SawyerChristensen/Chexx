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

    // MARK: - Flags hidden where they are claimed

    private var china: HiddenFlags { HiddenFlags(storefront: "CHN", region: "US") }

    /// Taiwan's flag is hidden from a player on mainland China's App Store, or whose device is set to
    /// mainland China, Hong Kong or Macau; anywhere else nothing is.
    func testTaiwansFlagIsHiddenInChina() {
        XCTAssertEqual(china.codes, ["TW"])
        XCTAssertEqual(HiddenFlags(storefront: nil, region: "CN").codes, ["TW"], "the Region setting is enough")
        XCTAssertEqual(HiddenFlags(storefront: "chn", region: nil).codes, ["TW"])
        XCTAssertTrue(HiddenFlags(storefront: "HKG", region: nil).hides("TW"))
        XCTAssertTrue(HiddenFlags(storefront: nil, region: "MO").hides("tw"))
        XCTAssertEqual(HiddenFlags(storefront: "TWN", region: "TW").codes, [])
        XCTAssertEqual(HiddenFlags(storefront: "USA", region: "US").codes, [])
        XCTAssertEqual(HiddenFlags(storefront: nil, region: nil).codes, [])
        XCTAssertEqual(HiddenFlags(storefront: "MAR", region: "CN").codes, ["EH", "TW"])
    }

    /// Israel's flag is hidden where Israel is not recognized, and only there.
    func testIsraelsFlagIsHiddenWhereItIsNotRecognized() {
        for storefront in ["SAU", "PAK", "IDN", "MYS", "BGD", "IRQ", "MDV", "MRT"] {
            XCTAssertEqual(HiddenFlags(storefront: storefront, region: nil).codes, ["IL"], storefront)
        }
        XCTAssertEqual(HiddenFlags(storefront: nil, region: "DZ").codes, ["IL"])
        XCTAssertEqual(HiddenFlags(storefront: "COM", region: nil).codes, ["IL", "YT"])
        for storefront in ["ISR", "ARE", "EGY", "JOR", "BHR", "TUR", "USA", "CUB", "VEN", "MLI", "NER"] {
            XCTAssertEqual(HiddenFlags(storefront: storefront, region: nil).codes, [], storefront)
        }
        let saudiArabia = HiddenFlags(storefront: "SAU", region: "SA")
        XCTAssertEqual(saudiArabia.shown("Noa 🇮🇱"), "Noa")
        XCTAssertEqual(Country.name("Noa", withFlagOf: "IL", hiding: saudiArabia), "Noa")
        let offered = Country.offered(hiding: saudiArabia).map(\.code)
        XCTAssertFalse(offered.contains("IL"))
        XCTAssertTrue(offered.contains("PS"))
    }

    /// A player in China is not offered Taiwan; China, Hong Kong and Macau are still there.
    func testThePickerLeavesOutAHiddenFlag() {
        let offered = Country.offered(hiding: china).map(\.code)
        XCTAssertFalse(offered.contains("TW"))
        for code in ["CN", "HK", "MO", "US"] { XCTAssertTrue(offered.contains(code), code) }
        XCTAssertEqual(offered.count, Country.all.count - 1)
        XCTAssertEqual(Country.offered(hiding: .none).count, Country.all.count)
        XCTAssertNil(Country.ofDevice(Locale(identifier: "zh_TW"), hiding: china))
        XCTAssertEqual(Country.ofDevice(Locale(identifier: "zh_TW"), hiding: .none)?.code, "TW")
    }

    /// Anyone's name, a player's own or an opponent's, is shown without a hidden flag: put together
    /// here, or as it arrived from someone nearby or in a game's link.
    func testANameLosesAHiddenFlag() {
        XCTAssertEqual(Country.name("Lin", withFlagOf: "TW", hiding: china), "Lin")
        XCTAssertEqual(Country.name("Lin", withFlagOf: "TW", hiding: .none), "Lin 🇹🇼")
        XCTAssertEqual(Country.name("Wei", withFlagOf: "CN", hiding: china), "Wei 🇨🇳")
        XCTAssertEqual(china.shown("Lin 🇹🇼"), "Lin")
        XCTAssertEqual(china.shown("Sam 🇳🇿"), "Sam 🇳🇿")
        XCTAssertEqual(china.shown("Lin"), "Lin")
        XCTAssertEqual(HiddenFlags.none.shown("Lin 🇹🇼"), "Lin 🇹🇼")
    }

    /// Every flag hidden is one the picker lists, and every region it is hidden in has its App
    /// Store's three letters, which name the same place: a typo in either would hide nothing.
    func testEveryHiddenFlagAndRegionIsReal() {
        let english = Locale(identifier: "en")
        XCTAssertEqual(Set(HiddenFlags.storefronts.values), Set(HiddenFlags.byFlag.values.joined()))
        XCTAssertEqual(HiddenFlags.storefronts.count, Set(HiddenFlags.storefronts.values).count)
        for (storefront, region) in HiddenFlags.storefronts {
            XCTAssertNotNil(english.localizedString(forRegionCode: region), region)
            XCTAssertEqual(english.localizedString(forRegionCode: storefront),
                           english.localizedString(forRegionCode: region), storefront)
        }
        for code in HiddenFlags.byFlag.keys {
            XCTAssertNotNil(Country.withCode(code), "\(code) is not in the picker")
        }
    }

    func testAFlagNamesItsCode() {
        for country in Country.all {
            XCTAssertEqual(Country.code(ofFlag: country.emoji), country.code)
        }
        XCTAssertNil(Country.code(ofFlag: "😀"))
        XCTAssertNil(Country.code(ofFlag: "TW"))
        XCTAssertNil(Country.code(ofFlag: ""))
    }
}
