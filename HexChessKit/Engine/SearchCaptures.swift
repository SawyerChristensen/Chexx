import HexChessCore

extension Search {
    /// Checks are answered in full this far into the captures. Further on, positions with many
    /// queens would never end.
    private static let checkDepth = 2

    /// Plays out captures until the position is quiet. Otherwise winning a defended pawn would look
    /// good, because the recapture is one move too far away to see.
    func searchCaptures(
        ply: Int, _ alpha: Int, _ beta: Int, _ total: Int, _ inCheck: Bool, depth: Int = 0
    ) -> Int {
        if shouldStop() { return 0 }
        let mustEscape = inCheck && depth < Self.checkDepth
        var alpha = alpha
        var best = -Score.infinity
        if !mustEscape {
            best = board.side == 0 ? total : -total
            if best >= beta || ply >= MoveOrdering.maxPly { return best }
            alpha = max(alpha, best)
        }
        let standing = best

        let first = moves.count
        defer { moves.cut(to: first) }
        board.addMoves(mustEscape ? .all : .captures, to: moves)
        ordering.score(moves, from: first, on: board, remembered: .none, ply: ply)

        var tried = 0
        for index in first..<moves.count {
            let move = moves.takeBest(at: index)
            if !mustEscape, isPointless(move, standing, alpha) { continue }
            let undo = make(move)
            if board.leftKingInCheck {
                unmake(undo)
                continue
            }
            tried += 1
            let score = -searchCaptures(
                ply: ply + 1, -beta, -alpha, total + evaluation.change(undo, board), board.isInCheck,
                depth: depth + 1)
            unmake(undo)
            if isStopped { return 0 }
            if score > best {
                best = score
                alpha = max(alpha, score)
                if alpha >= beta { break }
            }
        }
        if mustEscape, tried == 0 { return Score.mated(ply: ply) }
        return best
    }

    /// Whether a capture would not be enough even if the piece were free, or gives up a piece for a
    /// lesser one that is defended.
    private func isPointless(_ move: Move, _ standing: Int, _ alpha: Int) -> Bool {
        guard move.promotion == nil else { return false }
        let victim = ordering.value(of: board.cells[Int(move.to.raw)])
        if standing + victim * 100 + 200 <= alpha { return true }
        return ordering.value(of: board.cells[Int(move.from.raw)]) > victim
            && board.isAttacked(move.to.raw, by: board.side ^ 1)
    }
}
