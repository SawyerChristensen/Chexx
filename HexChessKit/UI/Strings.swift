import Foundation
import HexChessCore

extension PieceKind {
    /// In the player's language. A new piece needs a string called `piece_` and its name.
    public var localizedName: String { packageString("piece_\(name)") }
}

extension Side {
    /// "White" or "Black", in the player's language.
    public var localizedName: String { packageString(name) }
}

extension Variant {
    /// In the player's language. A new variant needs a string called `variant_` and its id.
    public var localizedName: String { packageString("variant_\(id.rawValue)") }
}

extension Outcome {
    /// The winner as the app's and the iMessage app's string catalogs name a side, or nil for a
    /// draw, by the scoring of `variant`.
    public func winnerName(in variant: Variant) -> String? {
        variant.winner(of: self).map { $0 == .white ? "white" : "black" }
    }

    /// How the game ended, as the app's and the iMessage app's string catalogs name it.
    public var methodName: String {
        switch self {
        case .checkmate: "Checkmate"
        case .stalemate: "Stalemate"
        case .quietMoveLimit: "Fifty-Move Rule"
        case .repetition: "Threefold Repetition"
        case .resignation: "Resignation"
        case .agreement: "Agreement"
        }
    }
}

extension Outcome {
    /// How the game ended, in the player's language, as it stands alone beside "You won" or "You
    /// lost": "Checkmate", "Resignation". The app's and the iMessage app's own catalogues word
    /// `methodName` to fit inside "White wins by …!", which in many languages is another form.
    public var localizedEnding: String { packageString(methodName) }
}

/// From this package's own strings. `Bundle.main` would be the extension's under iMessage.
func packageString(_ key: String) -> String {
    Bundle.module.localizedString(forKey: key, value: nil, table: nil)
}

/// Korean writes a particle one way after a word that ends in a consonant and another after one
/// that ends in a vowel: 비숍이 but 나이트가, 룩을 but 나이트를, f10으로 but h8로. A string that has a
/// word put into it can only write both, "이(가)", "을(를)", "(으)로", which reads as a machine's;
/// this keeps the one the word before it takes. A pair after something it cannot read stays as
/// written, and other languages have no such pairs.
enum KoreanParticles {
    private enum Ending {
        case vowel, consonant
        /// ㄹ, a consonant before 이 and 을 but a vowel before 로.
        case rieul
    }

    /// Each pair as a translator writes it, and the particle after a consonant and after a vowel.
    private static let pairs: [(written: String, afterConsonant: String, afterVowel: String)] = [
        ("이(가)", "이", "가"), ("가(이)", "이", "가"),
        ("을(를)", "을", "를"), ("를(을)", "을", "를"),
        ("은(는)", "은", "는"), ("는(은)", "은", "는"),
        ("과(와)", "과", "와"), ("와(과)", "과", "와"),
        ("(으)로", "으로", "로"),
    ]

    /// The digits as Korean reads a tile's number: 일, 이, 삼, 사, 오, 육, 칠, 팔, 구, and a 0 is
    /// the end of 십.
    private static let digits: [Ending] = [
        .consonant, .rieul, .vowel, .consonant, .vowel, .vowel, .consonant, .rieul, .rieul, .vowel,
    ]

    static func resolved(_ text: String) -> String {
        guard text.contains("(") else { return text }
        var out = ""
        var rest = Substring(text)
        next: while let first = rest.first {
            for pair in pairs where rest.hasPrefix(pair.written) {
                guard let ending = out.last.flatMap(ending(of:)) else { break }
                let consonant = pair.written == "(으)로" ? ending == .consonant : ending != .vowel
                out += consonant ? pair.afterConsonant : pair.afterVowel
                rest = rest.dropFirst(pair.written.count)
                continue next
            }
            out.append(first)
            rest = rest.dropFirst()
        }
        return out
    }

    private static func ending(of character: Character) -> Ending? {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return nil }
        switch scalar.value {
        case 0xAC00...0xD7A3:
            // A syllable's final consonant, if any, is its offset from 가 modulo 28; ㄹ is 8.
            let final = (scalar.value - 0xAC00) % 28
            return final == 0 ? .vowel : final == 8 ? .rieul : .consonant
        case 0x30...0x39:
            return digits[Int(scalar.value - 0x30)]
        default:
            return nil
        }
    }
}
