import HexChessCore

extension Game {
    /// The last move as VoiceOver says it when it is played: who moved, what they did, and what it
    /// leaves the other side with. "Black, Bishop to a4. Check!", or "White, Pawn took rook on
    /// k10, Queen" for a pawn that became one. Nil before the first move.
    ///
    /// Longer than `lastMoveLine`, which is read beside a board that shows the rest.
    public var spokenLastMove: String? {
        guard let record = lastMove, let mover = variant.kind(withID: record.piece.kind) else { return nil }
        let taken = record.captured.flatMap { variant.kind(withID: $0.kind) }
        let became = record.move.promotion.flatMap { variant.kind(withID: $0) }
        let move = [
            record.piece.side.localizedName,
            LiveGame.moveWords(mover, taking: taken, to: board.name(of: record.move.to)),
            became?.localizedName,
        ]
        return Speech.sentences(move.compactMap { $0 }.joined(separator: ", "), spokenStanding)
    }

    /// Check, or how the game ended if the board ended it; nil otherwise. A resignation or a draw
    /// agreed is no move's doing: the game-over card says it.
    private var spokenStanding: String? {
        guard let outcome else { return position.isInCheck ? packageString("Check!") : nil }
        guard outcome.isOnTheBoard else { return nil }
        guard variant.winner(of: outcome) == nil else { return outcome.localizedEnding }
        return String(format: packageString("Draw by %@!"), outcome.localizedEnding)
    }
}

extension BoardShape {
    /// The tiles in the order VoiceOver goes through them: rank by rank from the far side of the
    /// board, each from left to right as `side` sees it, the way a chess player reads a board out.
    /// The pieces set up come together so, a whole rank of Black's pawns one after another.
    func readingOrder(seenFrom side: Side) -> [Cell] {
        let whitesOrder = allCells.sorted { a, b in
            let (above, below) = (rank(of: a), rank(of: b))
            return above == below ? file(of: a) < file(of: b) : above > below
        }
        return side == .white ? whitesOrder : whitesOrder.reversed()
    }
}
