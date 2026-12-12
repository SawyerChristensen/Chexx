import Foundation

/// The flags a player is not shown where they are: the flag of a place that the government there
/// claims as its own, or of a state it does not recognize (Sawyer, December 2026: so that no
/// country's App Store takes the app down over a flag). Taiwan's above all, which mainland China's
/// App Store refuses, and which iOS itself does not draw on a phone set to mainland China and leaves
/// off the emoji keyboard in Hong Kong and Macau.
///
/// A hidden flag is not in the picker, not on the player's own profile, and not after anyone's name,
/// the player's or an opponent's: on the board, the game-over card, the leaderboard, and a game's
/// link sent from here. Everyone elsewhere still sees it, and the player keeps it on the server.
struct HiddenFlags: Equatable, Sendable {
    /// The region codes ("TW") whose flags are hidden.
    let codes: Set<String>

    /// Each flag, and the regions it is hidden in, by their two letters.
    static let byFlag: [String: Set<String>] = [
        // Taiwan, which China claims; and so in Hong Kong and Macau.
        "TW": ["CN", "HK", "MO"],
        // Western Sahara, which Morocco claims.
        "EH": ["MA"],
        // North Korea: South Korea's constitution claims the whole peninsula.
        "KP": ["KR"],
        // South Georgia and the South Sandwich Islands, which Argentina claims.
        "GS": ["AR"],
        // Mayotte, which the Comoros claim.
        "YT": ["KM"],
        // Israel, where it is not recognized: the 23 members of the UN that Wikipedia and Mappr
        // both said did not recognize it in 2026, Mauritania, which withdrew its recognition in
        // 2010, and the Maldives, which has turned away Israeli passports since April 2025. Not
        // Cuba, Venezuela, Mali or Niger, which broke off relations but still recognize it.
        "IL": [
            "AF", "BD", "BN", "DJ", "DZ", "ID", "IQ", "IR", "KM", "KP", "KW", "LB", "LY",
            "MR", "MV", "MY", "OM", "PK", "QA", "SA", "SD", "SO", "SY", "TN", "YE",
        ],
    ]

    /// The same regions as the App Store names them (`Storefront.countryCode`), by three letters.
    static let storefronts: [String: String] = [
        "AFG": "AF", "ARG": "AR", "BGD": "BD", "BRN": "BN", "CHN": "CN", "COM": "KM", "DJI": "DJ",
        "DZA": "DZ", "HKG": "HK", "IDN": "ID", "IRN": "IR", "IRQ": "IQ", "KOR": "KR", "KWT": "KW",
        "LBN": "LB", "LBY": "LY", "MAC": "MO", "MAR": "MA", "MDV": "MV", "MRT": "MR", "MYS": "MY",
        "OMN": "OM", "PAK": "PK", "PRK": "KP", "QAT": "QA", "SAU": "SA", "SDN": "SD", "SOM": "SO",
        "SYR": "SY", "TUN": "TN", "YEM": "YE",
    ]

    init(codes: Set<String>) {
        self.codes = codes
    }

    /// The flags hidden from a player whose App Store is `storefront` ("CHN") or whose device's
    /// Region setting is `region` ("CN"). Either is enough: the App Store's is known only once
    /// StoreKit has answered, and not at all without an Apple Account, and iOS hides Taiwan's flag
    /// by the Region setting.
    init(storefront: String?, region: String?) {
        let regions = Set([storefront.flatMap { Self.storefronts[$0.uppercased()] }, region?.uppercased()]
            .compactMap { $0 })
        codes = Set(Self.byFlag.filter { !$0.value.isDisjoint(with: regions) }.keys)
    }

    static let none = HiddenFlags(codes: [])

    /// On this device: the App Store it last reported (`AppStoreRegion`), and its Region setting.
    static var here: HiddenFlags {
        HiddenFlags(storefront: AppStoreRegion.remembered(), region: Locale.current.region?.identifier)
    }

    func hides(_ code: String) -> Bool { codes.contains(code.uppercased()) }

    /// A name that arrived with its flag already on it ("Sam 🇹🇼"), from someone nearby or a game's
    /// link, without the flag where it is hidden.
    func shown(_ name: String) -> String {
        let (bare, flag) = Country.split(name)
        guard let flag, let code = Country.code(ofFlag: flag), hides(code) else { return name }
        return bare
    }
}
