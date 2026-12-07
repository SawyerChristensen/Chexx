import Foundation
import HexChessCore

extension Game {
    /// The last move in words, "Rook to i5" or "Bishop took pawn on k7", as the Live Activity
    /// says it (`LiveGame.moveLine`): the piece a pawn became, if it promoted. Nil before the
    /// first move. Who moved goes without saying: whoever is not to move now.
    ///
    /// In an iMessage bubble, and in the line Messages shows for a bubble it has folded away.
    public var lastMoveLine: String? {
        guard let record = lastMove,
              let mover = variant.kind(withID: record.move.promotion ?? record.piece.kind) else { return nil }
        let tile = board.name(of: record.move.to)
        if let taken = record.captured.flatMap({ variant.kind(withID: $0.kind) }) {
            return String(
                format: packageString("%@ took %@ on %@"), mover.localizedName,
                LiveGame.nameInASentence(taken), tile)
        }
        return String(format: packageString("%@ to %@"), mover.localizedName, tile)
    }
}
