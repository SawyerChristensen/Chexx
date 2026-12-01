import HexChessCore

/// Which moves to try first. Alpha-beta search skips more the sooner it meets a good one.
final class MoveOrdering {
    static let maxPly = 128

    /// Quiet moves that refuted a sibling position, two for each depth.
    private var killers = [(Move, Move)](repeating: (.none, .none), count: maxPly)
    /// How often a quiet move refuted anything. By piece code × cell.
    private let history: UnsafeMutablePointer<Int32>
    private let historyCount: Int
    private let pieceValues: [Int]
    private let cellCount: Int

    init(_ variant: Variant) {
        cellCount = variant.board.cellCount
        historyCount = 32 * cellCount
        history = .allocate(capacity: historyCount)
        history.initialize(repeating: 0, count: historyCount)
        pieceValues = (0..<32).map { code in
            variant.pieces.first { $0.id.rawValue == UInt8(code).codeKind }.map {
                $0.isRoyal ? 20 : $0.value
            } ?? 0
        }
    }

    deinit { history.deallocate() }

    func startNewSearch() {
        for ply in killers.indices { killers[ply] = (.none, .none) }
        for index in 0..<historyCount { history[index] /= 4 }
    }

    /// Scores the moves from `first` on: the remembered best move, then captures (the most valuable
    /// victim by the least valuable attacker) and promotions, then quiet moves that have worked.
    func score(_ moves: MoveStack, from first: Int, on board: Board, remembered: Move, ply: Int) {
        let (killer1, killer2) = ply < Self.maxPly ? killers[ply] : (.none, .none)
        for index in first..<moves.count {
            let move = moves[index]
            let score: Int
            if move == remembered {
                score = 1 << 30
            } else {
                let victim = board.cells[Int(move.to.raw)]
                let mover = board.cells[Int(move.from.raw)]
                if victim != 0 || move.promotion != nil {
                    let gain = pieceValues[Int(victim)]
                        + (move.promotion.map { pieceValues[Int($0.rawValue)] } ?? 0)
                    score = 1 << 28 + gain * 64 - pieceValues[Int(mover)]
                } else if move == killer1 {
                    score = 1 << 27
                } else if move == killer2 {
                    score = 1 << 26
                } else {
                    score = Int(history[Int(mover) * cellCount + Int(move.to.raw)])
                }
            }
            moves.setScore(score, at: index)
        }
    }

    /// Remembers a quiet move good enough that the other side would avoid the position.
    func remember(_ move: Move, by mover: UInt8, depth: Int, ply: Int) {
        if ply < Self.maxPly, killers[ply].0 != move { killers[ply] = (move, killers[ply].0) }
        let index = Int(mover) * cellCount + Int(move.to.raw)
        history[index] = min(history[index] + Int32(depth * depth), 1 << 24)
    }

    func value(of code: UInt8) -> Int { pieceValues[Int(code)] }
}
