import Foundation

/// A country a player can represent, by its ISO region code.
struct Country: Hashable {
    let code: String     // "US", "DE", "FR"

    var emoji: String { Self.flagEmoji(forCode: code) }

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

    // Converts an ISO region code (e.g. "US") into its flag emoji without needing the full `countries` list.
    static func flagEmoji(forCode code: String) -> String {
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
