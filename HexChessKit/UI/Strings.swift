import Foundation
import HexChessCore

extension PieceKind {
    /// In the player's language. A new piece needs a string called `piece_` and its name.
    var localizedName: String { packageString("piece_\(name)") }
}

extension Side {
    var localizedName: String { packageString(name) }
}

/// From this package's own strings. `Bundle.main` would be the extension's under iMessage.
func packageString(_ key: String) -> String {
    Bundle.module.localizedString(forKey: key, value: nil, table: nil)
}
