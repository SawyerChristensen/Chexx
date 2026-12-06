/// How a game ended on the board.
public enum Outcome: Hashable, Sendable {
    case checkmate(winner: Side)
    /// Not a draw in Gliński's game: `by` left the other side without a move and scores more.
    case stalemate(by: Side)
    case quietMoveLimit
    case repetition
    /// The other side gave the game up. The players end a game so, not the board (`Game.ended`).
    case resignation(winner: Side)
    /// The players agreed a draw.
    case agreement

    /// Whose result this was, however it is scored.
    public var winner: Side? {
        switch self {
        case .checkmate(let side), .stalemate(let side), .resignation(let side): side
        case .quietMoveLimit, .repetition, .agreement: nil
        }
    }

    /// The rules ended the game, from the position on the board; false where the players did.
    public var isOnTheBoard: Bool {
        switch self {
        case .checkmate, .stalemate, .quietMoveLimit, .repetition: true
        case .resignation, .agreement: false
        }
    }
}

extension Variant {
    /// From 0 to 1. The two sides' scores add up to 1.
    public func score(of side: Side, for outcome: Outcome) -> Double {
        switch outcome {
        case .checkmate(let winner), .resignation(let winner): side == winner ? 1 : 0
        case .stalemate(let winner): side == winner ? scoring.stalemate : 1 - scoring.stalemate
        case .quietMoveLimit, .repetition, .agreement: 0.5
        }
    }

    /// Who won, by this variant's scoring: nil for a draw. A stalemate has a winner in Gliński's
    /// game and none where it scores a half each.
    public func winner(of outcome: Outcome) -> Side? {
        guard let side = outcome.winner, score(of: side, for: outcome) > 0.5 else { return nil }
        return side
    }
}
