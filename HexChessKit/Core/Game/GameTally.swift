/// What has happened so far in a game. Only a function of its moves.
public struct GameTally: Sendable {
    /// Tiles a piece has landed on.
    public private(set) var visited: Set<Cell> = []
    private var promotions = [0, 0]
    private var checks = [0, 0]
    private var occurrences: [UInt64: Int]

    init(start: Position) { occurrences = [start.hash: 1] }

    public func promotions(by side: Side) -> Int { promotions[Int(side.rawValue)] }
    /// Not counting checkmate.
    public func timesInCheck(_ side: Side) -> Int { checks[Int(side.rawValue)] }

    /// How often this position has occurred.
    public func occurrences(of position: Position) -> Int { occurrences[position.hash] ?? 0 }

    mutating func add(_ record: MoveRecord, reaching position: Position) {
        visited.insert(record.move.to)
        if record.move.promotion != nil { promotions[Int(record.piece.side.rawValue)] += 1 }
        if record.isCheck && !record.isCheckmate { checks[Int(position.sideToMove.rawValue)] += 1 }

        // After a capture or pawn move, no earlier position can come back.
        if position.quietPlies == 0 { occurrences.removeAll(keepingCapacity: true) }
        occurrences[position.hash, default: 0] += 1
    }
}
