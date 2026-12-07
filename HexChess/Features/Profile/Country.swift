import Foundation

/// A country a player can represent, by its ISO region code.
struct Country: Hashable {
    let code: String     // "US", "DE", "FR"

    /// What a player who chose to show no flag has: "ZZ", which ISO gives no country, and which the
    /// server keeps like any other code. An empty code is a player who has not chosen, and who is
    /// given the device's.
    static let noFlag = Country(code: "ZZ")

    var emoji: String { Self.flagEmoji(forCode: code) ?? "" }

    var localizedName: String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    /// Every country in the picker, from `Countries.json` beside this file, read once. A country is
    /// added there by its code alone: its flag and its name in every language come from the code.
    static let all: [Country] = {
        guard let url = Bundle.main.url(forResource: "Countries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let codes = try? JSONDecoder().decode([String].self, from: data) else {
            assertionFailure("Countries.json is missing from the app")
            return []
        }
        return codes.map(Country.init(code:))
    }()

    /// In the order the picker lists them: by name, in the player's language.
    static let sortedByName = all.sorted { $0.localizedName < $1.localizedName }

    static func withCode(_ code: String) -> Country? { all.first { $0.code == code } }

    /// The country in the device's Region setting, if the picker lists it: what a player represents
    /// until they choose. A setting anyone may read, with no permission, and nothing to do with
    /// where the device is.
    static func ofDevice(_ locale: Locale = .current) -> Country? {
        locale.region.flatMap { withCode($0.identifier) }
    }

    /// An ISO region code's flag (e.g. "US"), without needing the whole list. Nil where there is none
    /// to draw: no code, or `noFlag`'s.
    static func flagEmoji(forCode code: String) -> String? {
        guard !code.isEmpty, code != noFlag.code else { return nil }
        let base: UInt32 = 127397
        var emoji = ""
        for scalar in code.uppercased().unicodeScalars {
            if let flagScalar = Unicode.Scalar(base + scalar.value) {
                emoji.unicodeScalars.append(flagScalar)
            }
        }
        return emoji
    }
}
