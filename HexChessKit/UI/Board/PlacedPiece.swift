import HexChessCore

/// A piece on the board that can be recognised from one position to the next, so that it slides
/// instead of vanishing and reappearing.
struct PlacedPiece: Identifiable, Equatable {
    /// Where the piece began the game. No two pieces share one, and it lasts through promotion.
    let id: Cell
    let piece: Piece
    var cell: Cell
}

extension Game {
    /// Every piece on the board, in an order that does not change as they move.
    var placedPieces: [PlacedPiece] {
        let pieces = position.pieces
        var origins = Dictionary(uniqueKeysWithValues: pieces.map { ($0.cell, $0.cell) })
        for move in moves.reversed() {
            if let now = origins.removeValue(forKey: move.to) { origins[move.from] = now }
        }
        return origins
            .map { PlacedPiece(id: $0.key, piece: position[$0.value]!, cell: $0.value) }
            .sorted { $0.id < $1.id }
    }
}
