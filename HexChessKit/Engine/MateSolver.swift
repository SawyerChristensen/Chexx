import HexChessCore

/// Whether the side to move can force checkmate within a few moves, worked out by trying every
/// move: a proof, where the CPU's search, which prunes, gives only its opinion. For the puzzle
/// miner, which must know that a puzzle has one answer and no more; the app does not use it.
///
/// Stalemate is not mate, though Gliński's game scores it as most of a win. Draws by repetition
/// and by the quiet-move limit are not looked for: a puzzle starts with no moves behind it and is
/// over in five.
///
/// Not `Sendable`: one thread owns it.
package final class MateSolver {
    private let board: Board
    private let moves = MoveStack()
    /// The reply that last got the defender out, by how many moves the attacker had left. Tried
    /// first: what stops one attempt at a mate usually stops the next.
    private var lastEscape: [Move]
    /// Positions looked at since this was made.
    package private(set) var nodes = 0

    /// The longest mate that can be asked about.
    package static let longest = 6

    package init(_ variant: Variant) {
        board = Position(variant).board()
        lastEscape = Array(repeating: .none, count: MateSolver.longest + 1)
    }

    /// Every legal move that forces mate within `limit` moves, itself included, with the fewest
    /// it takes against the best defence.
    package func matingMoves(in position: Position, within limit: Int) -> [(move: Move, moves: Int)] {
        precondition((1...Self.longest).contains(limit))
        board.load(position)
        var found: [(move: Move, moves: Int)] = []
        for move in position.legalMoves() {
            let undo = board.make(move)
            if let left = (0..<limit).first(where: isLost(within:)) { found.append((move, left + 1)) }
            board.unmake(undo)
        }
        return found
    }

    /// Whether the side to move can force mate within `limit` moves. Stops at the first way found.
    /// - Parameter startingWithCheck: look only at first moves that give check. Many times
    ///   quicker, and misses only the mates that start quietly.
    package func canMate(in position: Position, within limit: Int, startingWithCheck: Bool = false) -> Bool {
        precondition((1...Self.longest).contains(limit))
        board.load(position)
        guard startingWithCheck else { return canMate(within: limit) }
        return position.legalMoves().contains { move in
            let undo = board.make(move)
            defer { board.unmake(undo) }
            return board.isInCheck && isLost(within: limit - 1)
        }
    }

    // MARK: - The tree

    /// The side to move, the attacker, has a move after which the defender is lost.
    private func canMate(within left: Int) -> Bool {
        let first = moves.count
        defer { moves.cut(to: first) }
        board.addMoves(to: moves)
        for index in first..<moves.count {
            let undo = board.make(moves[index])
            let mates = !board.leftKingInCheck && isLost(within: left - 1)
            board.unmake(undo)
            if mates { return true }
        }
        return false
    }

    /// The side to move, the defender, is mated now, or whatever it plays the attacker can mate
    /// within `left` more moves.
    private func isLost(within left: Int) -> Bool {
        nodes += 1
        let first = moves.count
        defer { moves.cut(to: first) }

        if left == 0 {
            guard board.isInCheck else { return false }
            board.addMoves(to: moves)
            for index in first..<moves.count where isLegal(moves[index]) { return false }
            return true
        }

        board.addMoves(to: moves)
        var canMove = false
        let escape = lastEscape[left]
        if escape != .none, (first..<moves.count).contains(where: { moves[$0] == escape }),
           getsOut(escape, left, &canMove) {
            return false
        }
        for index in first..<moves.count where moves[index] != escape {
            if getsOut(moves[index], left, &canMove) {
                lastEscape[left] = moves[index]
                return false
            }
        }
        // Without a move, it is mate if the king is in check and stalemate if not.
        return canMove || board.isInCheck
    }

    /// Whether a reply is legal and leaves the attacker without a mate within `left` moves.
    private func getsOut(_ move: Move, _ left: Int, _ canMove: inout Bool) -> Bool {
        let undo = board.make(move)
        defer { board.unmake(undo) }
        if board.leftKingInCheck { return false }
        canMove = true
        return !canMate(within: left)
    }

    private func isLegal(_ move: Move) -> Bool {
        let undo = board.make(move)
        defer { board.unmake(undo) }
        return !board.leftKingInCheck
    }
}
