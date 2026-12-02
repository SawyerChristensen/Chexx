extension Position {
    /// How many ways the next `depth` moves can be played. Any change to it is a change to the
    /// rules, so this is the first thing to check after touching them.
    package func perft(_ depth: Int) -> Int {
        depth == 0 ? 1 : board().perft(depth, MoveStack())
    }
}

extension Board {
    fileprivate func perft(_ depth: Int, _ moves: MoveStack) -> Int {
        let first = moves.count
        addMoves(to: moves)
        var nodes = 0
        for index in first..<moves.count {
            let undo = make(moves[index])
            if !leftKingInCheck { nodes += depth == 1 ? 1 : perft(depth - 1, moves) }
            unmake(undo)
        }
        moves.cut(to: first)
        return nodes
    }
}
