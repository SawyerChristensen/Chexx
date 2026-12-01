/// A move: where from, where to, and what a promoting pawn becomes.
public struct Move: Hashable, Sendable {
    public let from: Cell
    public let to: Cell
    public let promotion: PieceKind.ID?

    public init(from: Cell, to: Cell, promotion: PieceKind.ID? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }
}

/// A move that was played, and what it did.
public struct MoveRecord: Hashable, Sendable {
    public let move: Move
    /// The piece that moved, as it was before any promotion.
    public let piece: Piece
    public let captured: Piece?
    /// Where the captured piece stood. Only differs from `move.to` en passant.
    public let capturedOn: Cell?
    /// Tiles giving check to the other side.
    public let checkers: [Cell]
    public let isCheckmate: Bool
    /// For example "fxg5", "Qe7+" or "k10=Q#".
    public let notation: String

    public var isEnPassant: Bool { capturedOn != nil && capturedOn != move.to }
    public var isCheck: Bool { !checkers.isEmpty }
}
