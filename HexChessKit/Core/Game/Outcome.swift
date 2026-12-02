/// How a game ended on the board.
public enum Outcome: Hashable, Sendable {
    case checkmate(winner: Side)
    /// Not a draw in Gliński's game: `by` left the other side without a move and scores more.
    case stalemate(by: Side)
    case quietMoveLimit
    case repetition

    /// Whose result this was, however it is scored.
    public var winner: Side? {
        switch self {
        case .checkmate(let side), .stalemate(let side): side
        case .quietMoveLimit, .repetition: nil
        }
    }
}

extension Variant {
    /// From 0 to 1. The two sides' scores add up to 1.
    public func score(of side: Side, for outcome: Outcome) -> Double {
        switch outcome {
        case .checkmate(let winner): side == winner ? 1 : 0
        case .stalemate(let winner): side == winner ? scoring.stalemate : 1 - scoring.stalemate
        case .quietMoveLimit, .repetition: 0.5
        }
    }
}
