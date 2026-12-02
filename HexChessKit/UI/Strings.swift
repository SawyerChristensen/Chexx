import Foundation
import HexChessCore

extension PieceKind {
    /// In the player's language. A new piece needs a string called `piece_` and its name.
    public var localizedName: String { packageString("piece_\(name)") }
}

extension Side {
    var localizedName: String { packageString(name) }
}

extension Outcome {
    /// The winner as the app's and the iMessage app's string catalogs name a side, or nil for a draw.
    public var winnerName: String? {
        winner.map { $0 == .white ? "white" : "black" }
    }

    /// How the game ended, as the app's and the iMessage app's string catalogs name it.
    public var methodName: String {
        switch self {
        case .checkmate: "Checkmate"
        case .stalemate: "Stalemate"
        case .quietMoveLimit: "Fifty-Move Rule"
        case .repetition: "Threefold Repetition"
        }
    }
}

/// From this package's own strings. `Bundle.main` would be the extension's under iMessage.
func packageString(_ key: String) -> String {
    Bundle.module.localizedString(forKey: key, value: nil, table: nil)
}
