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

    /// What the picker offers: `sortedByName`, without the flags hidden here (`HiddenFlags`).
    static func offered(hiding hidden: HiddenFlags = .here) -> [Country] {
        sortedByName.filter { !hidden.hides($0.code) }
    }

    static func withCode(_ code: String) -> Country? { all.first { $0.code == code } }

    /// The country in the device's Region setting, if the picker offers it: what a player represents
    /// until they choose. A setting anyone may read, with no permission, and nothing to do with
    /// where the device is.
    static func ofDevice(_ locale: Locale = .current, hiding hidden: HiddenFlags = .here) -> Country? {
        locale.region.flatMap { withCode($0.identifier) }.flatMap { hidden.hides($0.code) ? nil : $0 }
    }

    /// A player's name as everyone else sees it: "Sam 🇳🇿", their name, a space and their flag, or
    /// the name alone where there is no flag. One string, so the flag is the name's size wherever
    /// it is shown, is cut short with it, and goes wherever the name goes: over Bluetooth and
    /// FaceTime, where nothing else carries it, and in a game's link. Put together once, where the
    /// name is read from the account or the server (Sawyer, December 2026: the flag was a view of
    /// its own beside the name, a size smaller, and a game nearby had none). A flag hidden here
    /// (`HiddenFlags`) is left off, so the name is alone.
    static func name(_ name: String, withFlagOf code: String, hiding hidden: HiddenFlags = .here) -> String {
        guard let flag = flagEmoji(forCode: code), !hidden.hides(code) else { return name }
        return name + " " + flag
    }

    /// `name(_:withFlagOf:)` taken apart again: "Sam 🇳🇿" is "Sam" and "🇳🇿", and a name that does
    /// not end in a space and a flag is itself, with none. For the game-over card, which names the
    /// winner without the flag and puts it on the player's picture, not after the name (Sawyer,
    /// December 2026: the flag was there three times over, and the names minuscule).
    static func split(_ name: String) -> (name: String, flag: String?) {
        guard let last = name.last, last.unicodeScalars.count == 2,
              last.unicodeScalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) }),
              name.dropLast().hasSuffix(" "), name.count > 2
        else { return (name, nil) }
        return (String(name.dropLast(2)), String(last))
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

    /// The region code a flag is drawn from: "🇹🇼" is "TW". Nil for anything but a flag's two
    /// letters.
    static func code(ofFlag flag: String) -> String? {
        let scalars = flag.unicodeScalars
        guard scalars.count == 2, scalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) }) else { return nil }
        return String(String.UnicodeScalarView(scalars.compactMap { Unicode.Scalar($0.value - 127397) }))
    }
}
