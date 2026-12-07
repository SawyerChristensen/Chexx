import Foundation
import HexChessCore

extension PieceKind {
    /// In the player's language. A new piece needs a string called `piece_` and its name.
    public var localizedName: String { packageString("piece_\(name)") }
}

extension Side {
    var localizedName: String { packageString(name) }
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
