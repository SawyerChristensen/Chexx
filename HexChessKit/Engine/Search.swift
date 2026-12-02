import HexChessCore

/// Finds the best move in a position. Remembers what it learned for the next one.
///
/// Every score is from the point of view of the side to move, so White's and Black's scores cannot
/// be mixed up. (In 1.x they were, while pondering.) Not `Sendable`: one thread owns it.
package final class Search {
    package struct Limits {
        package var depth = 60
        package var deadline: ContinuousClock.Instant?
        package var nodes = Int.max
        /// Try moves of the piece here first: the player has picked it up.
        package var firstFrom: Cell?

        package init() {}
    }

    package struct Result {
        package var move: Move
        package var score: Int
        package var depth: Int
        package var nodes: Int
    }

    let variant: Variant
    let evaluation: Evaluation
    let ordering: MoveOrdering
    let table = TranspositionTable()
    let moves = MoveStack()
    private let stalemateScore: Int

    package let board: Board
    private let path: PathHistory
    private let state: UnsafeMutablePointer<State>
    private var limits = Limits()

    /// Behind a pointer for speed, as in `Board`.
    private struct State {
        var nodes = 0
        var isStopped = false
        var rootDepth = 0
        var nodeLimit = Int.max
    }

    /// How many positions the last search looked at.
    package var nodes: Int { state.pointee.nodes }
    @inline(__always) var isStopped: Bool { state.pointee.isStopped }

    package init(_ variant: Variant) {
        self.variant = variant
        evaluation = Evaluation(variant)
        ordering = MoveOrdering(variant)
        board = Position(variant).board()
        path = PathHistory()
        state = .allocate(capacity: 1)
        state.initialize(to: State())
        stalemateScore = -Score.forResult(variant.scoring.stalemate)
    }

    deinit { state.deallocate() }

    // MARK: - The root

    /// Searches one move ahead, then two, and so on. Each pass tells the next what to try first,
    /// and leaves a move to play if time runs out.
    package func run(_ game: Game, _ limits: Limits, using random: inout some RandomNumberGenerator) -> Result? {
        start(game, limits)
        // Shuffled so that of equally good moves any may be played, and the first found is kept:
        // later scores are only bounds.
        var roots = game.position.legalMoves().shuffled(using: &random)
        if let first = limits.firstFrom { roots.sort { $0.from == first && $1.from != first } }
        guard var best = roots.first.map({ Result(move: $0, score: 0, depth: 0, nodes: 0) }) else { return nil }

        let total = evaluation.total(board)
        let startedAt = ContinuousClock.now
        for depth in 1...max(1, limits.depth) {
            guard let found = searchRoot(&roots, depth, total) else { break }
            best = Result(move: found.move, score: found.score, depth: depth, nodes: nodes)
            if isStopped || abs(best.score) > Score.surelyMate { break }
            if let deadline = limits.deadline {
                // The next pass takes several times as long as all so far.
                let now = ContinuousClock.now
                if now - startedAt > deadline - now { break }
            }
        }
        best.nodes = nodes
        return best
    }

    /// Legal moves and their true scores, for levels that do not always play the best one. Leaves
    /// out moves there was no time for.
    package func scores(_ game: Game, _ limits: Limits) -> [(move: Move, score: Int)] {
        start(game, limits)
        state.pointee.rootDepth = limits.depth
        let total = evaluation.total(board)
        var scored: [(move: Move, score: Int)] = []
        for move in game.position.legalMoves() {
            let undo = make(move)
            let next = total + evaluation.change(undo, board)
            let score = -search(
                depth: limits.depth - 1, ply: 1, -Score.infinity, Score.infinity, next, board.isInCheck)
            unmake(undo)
            if isStopped { break }
            scored.append((move, score))
        }
        return scored
    }

    private func start(_ game: Game, _ limits: Limits) {
        self.limits = limits
        board.load(game.position)
        path.start(with: game.hashes.dropLast())
        state.pointee = State(nodeLimit: limits.nodes)
        table.startNewSearch()
        ordering.startNewSearch()
    }

    /// Nil if stopped before the first move was finished.
    private func searchRoot(_ roots: inout [Move], _ depth: Int, _ total: Int) -> (move: Move, score: Int)? {
        state.pointee.rootDepth = depth
        var best: (move: Move, score: Int)?
        for (index, move) in roots.enumerated() {
            let alpha = best?.score ?? -Score.infinity
            let undo = make(move)
            let next = total + evaluation.change(undo, board)
            let inCheck = board.isInCheck
            var score = alpha + 1
            if best != nil {
                score = -search(depth: depth - 1, ply: 1, -alpha - 1, -alpha, next, inCheck)
            }
            if best == nil || score > alpha {
                score = -search(depth: depth - 1, ply: 1, -Score.infinity, -alpha, next, inCheck)
            }
            unmake(undo)
            if isStopped { break }
            if best == nil || score > alpha {
                best = (move, score)
                roots.remove(at: index)
                roots.insert(move, at: 0)
            }
        }
        return best
    }

    // MARK: - The tree

    /// The score of the position, if it lies between `alpha` and `beta`; otherwise only a bound.
    private func search(
        depth: Int, ply: Int, _ alpha: Int, _ beta: Int, _ total: Int, _ inCheck: Bool,
        mayPass: Bool = true
    ) -> Int {
        if shouldStop() { return 0 }
        if isDraw { return Score.draw }

        // Look further when in check: the threat is not over yet. Only so far, because a game may
        // have a check to give on every move.
        let depth = inCheck && ply < state.pointee.rootDepth * 2 ? depth + 1 : depth
        if depth <= 0 || ply >= MoveOrdering.maxPly {
            return searchCaptures(ply: ply, alpha, beta, total, inCheck)
        }

        // No move here can beat a mate already found nearer the root.
        var alpha = max(alpha, Score.mated(ply: ply))
        let beta = min(beta, -Score.mated(ply: ply + 1))
        if alpha >= beta { return alpha }

        let hash = board.hash
        let isWide = beta - alpha > 1
        var remembered = Move.none
        if let entry = table[hash] {
            remembered = entry.move
            if !isWide, Int(entry.depth) >= depth {
                let score = Score.toNode(Int(entry.score), ply: ply)
                switch entry.bound {
                case .exact: return score
                case .atLeast where score >= beta: return score
                case .atMost where score <= alpha: return score
                default: break
                }
            }
        }

        if mayPass, !isWide, !inCheck, depth >= 3, hasPieceBesidesPawns,
           let score = searchPassing(depth, ply, beta, total) {
            return score
        }

        let startAlpha = alpha
        var best = -Score.infinity
        var bestMove = Move.none
        var tried = 0

        let first = moves.count
        defer { moves.cut(to: first) }
        board.addMoves(to: moves)
        ordering.score(moves, from: first, on: board, remembered: remembered, ply: ply)

        for index in first..<moves.count {
            let move = moves.takeBest(at: index)
            let undo = make(move)
            if board.leftKingInCheck {
                unmake(undo)
                continue
            }
            tried += 1
            let isQuiet = undo.captured == 0 && move.promotion == nil
            let givesCheck = board.isInCheck
            let next = total + evaluation.change(undo, board)

            var score: Int
            if tried == 1 {
                score = -search(depth: depth - 1, ply: ply + 1, -beta, -alpha, next, givesCheck)
            } else {
                // A quick look first; the full one only if the move might be the new best.
                let reduced = isQuiet && !inCheck && !givesCheck && depth >= 3 && tried > 3
                    ? (tried > 12 && depth >= 5 ? 2 : 1) : 0
                score = -search(
                    depth: depth - 1 - reduced, ply: ply + 1, -alpha - 1, -alpha, next, givesCheck)
                if score > alpha, reduced > 0 {
                    score = -search(depth: depth - 1, ply: ply + 1, -alpha - 1, -alpha, next, givesCheck)
                }
                if score > alpha, score < beta {
                    score = -search(depth: depth - 1, ply: ply + 1, -beta, -alpha, next, givesCheck)
                }
            }
            unmake(undo)
            if isStopped { return 0 }

            if score > best {
                best = score
                bestMove = move
                alpha = max(alpha, score)
                if alpha >= beta {
                    if isQuiet { ordering.remember(move, by: undo.moved, depth: depth, ply: ply) }
                    break
                }
            }
        }

        if tried == 0 { return inCheck ? Score.mated(ply: ply) : stalemateScore }
        table.store(
            hash, bestMove, score: best, depth: depth, ply: ply,
            best >= beta ? .atLeast : best > startAlpha ? .exact : .atMost)
        return best
    }

    /// If letting the other side move twice still leaves this position too good for them to allow,
    /// there is no need to look for a real move.
    private func searchPassing(_ depth: Int, _ ply: Int, _ beta: Int, _ total: Int) -> Int? {
        path.append(board.hash)
        let undo = board.makeNull()
        let score = -search(
            depth: depth - 3, ply: ply + 1, -beta, -beta + 1, total, false, mayPass: false)
        path.removeLast()
        board.unmakeNull(undo)
        guard !isStopped, score >= beta else { return nil }
        return score > Score.surelyMate ? beta : score
    }

    // MARK: - Moves and draws

    func make(_ move: Move) -> Board.Undo {
        path.append(board.hash)
        return board.make(move)
    }

    func unmake(_ undo: Board.Undo) {
        board.unmake(undo)
        path.removeLast()
    }

    /// One repetition is enough: if it was best to come back here once, it will be again.
    private var isDraw: Bool {
        let draws = variant.draws
        if let limit = draws.quietMoveLimit, board.quietPlies >= limit * 2 { return true }
        return draws.repetitionLimit != nil && path.contains(board.hash, within: board.quietPlies)
    }

    /// Passing is never right in an ending where having to move is what loses.
    private var hasPieceBesidesPawns: Bool {
        for cell in 0..<board.rules.cellCount {
            let code = board.cells[cell]
            if code != 0, code.codeSide == board.side,
               !board.rules.isPawn[Int(code)], !board.rules.isRoyal[Int(code)] { return true }
        }
        return false
    }

    func shouldStop() -> Bool {
        state.pointee.nodes += 1
        if state.pointee.isStopped { return true }
        if nodes >= state.pointee.nodeLimit {
            state.pointee.isStopped = true
        } else if nodes & 1023 == 0 {
            state.pointee.isStopped = Task.isCancelled
                || limits.deadline.map { ContinuousClock.now >= $0 } ?? false
        }
        return state.pointee.isStopped
    }
}
