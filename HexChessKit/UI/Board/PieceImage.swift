import HexChessCore
import SwiftUI

/// A piece's artwork, found by its side and its kind's name. On the board, and wherever the app
/// shows a piece off it: the pieces taken, in a game's player bars.
public struct PieceImage: View {
    let name: String

    public init(piece: Piece, variant: Variant) {
        let kind = variant.kind(withID: piece.kind)?.name ?? ""
        name = "\(piece.side.name)_\(kind)"
    }

    public var body: some View {
        Image(name, bundle: .module)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }
}

extension Side {
    /// Permanent: names artwork and translations.
    var name: String { self == .white ? "white" : "black" }
}
