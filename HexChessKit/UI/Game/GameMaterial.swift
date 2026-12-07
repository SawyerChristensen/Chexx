import HexChessCore

/// What each side has taken in a game, and who is ahead on the board, as the player bars show
/// them (the app's `PlayerBar`, the iMessage app's `MessagesSeatBar`): chess.com's row of captured pieces and its "+3".
public struct GameMaterial: Equatable, Sendable {
    private let takenByWhite: [Piece]
    private let takenByBlack: [Piece]
    /// White's pieces on the board less Black's, by the pieces' values.
    private let balance: Int

    public init(_ game: Game) {
        let variant = game.variant
        func value(_ piece: Piece) -> Int { variant.kind(withID: piece.kind)?.value ?? 0 }

        var white: [Piece] = [], black: [Piece] = []
        for record in game.records {
            guard let captured = record.captured else { continue }
            if record.piece.side == .white { white.append(captured) } else { black.append(captured) }
        }
        // The least valuable first, the pieces of a kind together: pawns, knights, bishops, rooks,
        // queens.
        func inOrder(_ pieces: [Piece]) -> [Piece] {
            pieces.sorted { (value($0), $0.kind.rawValue) < (value($1), $1.kind.rawValue) }
        }
        takenByWhite = inOrder(white)
        takenByBlack = inOrder(black)
        // From the board, not from what was taken: a promoted pawn counts as what it became.
        balance = game.position.pieces.reduce(0) { sum, placed in
            sum + (placed.piece.side == .white ? 1 : -1) * value(placed.piece)
        }
    }

    /// The pieces `side` has taken, the least valuable first.
    public func taken(by side: Side) -> [Piece] {
        side == .white ? takenByWhite : takenByBlack
    }

    /// By how much `side` is ahead on the board; nil unless it is.
    public func lead(of side: Side) -> Int? {
        let lead = side == .white ? balance : -balance
        return lead > 0 ? lead : nil
    }
}
