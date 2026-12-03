import HexChessCore

/// Looks for puzzles in positions from real games. For the `hexchess puzzles` miner; the app does
/// not use it.
///
/// It only reads the search's scores: `Search.scores` already scores every legal move in full,
/// which is what telling the best move from the second best needs. `run` is unchanged.
package final class PuzzleFinder {
    package var rule = OnlyMoveRule()
    /// The most moves the solver makes.
    package var maxSolverMoves = 3
    /// Moves ahead, counting each side's. Five sees a mate in three.
    package let depth: Int
    /// Positions one search may look at. A search cut short leaves moves unscored, and the
    /// position is passed over rather than judged on part of the moves.
    package var nodeLimit = 20_000_000

    private let search: Search
    private let variant: Variant

    package init(_ variant: Variant, depth: Int = 5) {
        self.variant = variant
        self.depth = depth
        search = Search(variant)
    }

    /// The puzzle that starts here, if there is one.
    /// - Parameter previous: the move that led here, if known. A solution that only takes back on
    ///   its tile is too easy to set.
    package func puzzle(at game: Game, after previous: MoveRecord? = nil) -> Puzzle? {
        guard game.outcome == nil else { return nil }
        let standing = standing(game)

        // A quick look first: most positions hold nothing to win.
        guard let quick = best(game, depth: depth),
              OnlyMoveRule.isMate(quick.score) || quick.score - standing >= rule.gain else { return nil }

        guard let scored = scores(game, depth: depth),
              let first = rule.winningMove(scored, standing: standing) else { return nil }
        if let previous, previous.captured != nil, first.to == previous.move.to { return nil }

        let mates = OnlyMoveRule.isMate(scored.map(\.score).max() ?? 0)
        guard let line = line(from: game, first: first), let end = play(line, from: game) else { return nil }

        let goal: Puzzle.Goal
        if end.outcome == .checkmate(winner: game.sideToMove) {
            goal = .mate(in: (line.count + 1) / 2)
        } else {
            // A mate the search saw, but further off than the solver's moves allow; or a stalemate,
            // which Gliński's game scores as most of a win.
            guard !mates, end.outcome == nil else { return nil }
            let gain = scored.map(\.score).max()! - standing
            guard materialBalance(end, for: game.sideToMove) - materialBalance(game, for: game.sideToMove)
                >= rule.gain - 100 else { return nil }
            goal = .material(gain: gain)
        }
        let (depthNeeded, decoys) = difficulty(game, first, standing)
        return Puzzle(game: game, line: line, goal: goal, depthNeeded: depthNeeded, decoys: decoys)
    }

    // MARK: - The line

    /// The solver's moves and the defender's best replies, for as long as the solver has only one
    /// good move each time. A line that wins material ends on the move that takes it.
    private func line(from start: Game, first: Move) -> [Move]? {
        var game = start
        var line: [Move] = []
        var move = first
        while true {
            guard let next = try? game.playing(move).game else { return nil }
            line.append(move)
            game = next
            guard game.outcome == nil, (line.count + 1) / 2 < maxSolverMoves,
                  let reply = best(game, depth: depth - 1)?.move,
                  let answered = try? game.playing(reply).game, answered.outcome == nil,
                  let scored = scores(answered, depth: depth),
                  let only = rule.onlyMove(scored) else { break }
            line += [reply]
            game = answered
            move = only
        }
        if case .checkmate = game.outcome { return line }
        return trimmedToLastCapture(line, from: start)
    }

    /// Drops the solver's quiet moves after the last one that took something or promoted, with
    /// the replies before them.
    private func trimmedToLastCapture(_ line: [Move], from start: Game) -> [Move]? {
        guard let records = play(line, from: start)?.records else { return nil }
        let solverIndices = Array(stride(from: 0, to: records.count, by: 2))
        guard let last = solverIndices.last(where: { index in
            records[index].captured != nil || records[index].move.promotion != nil
        }) else { return nil }
        return Array(line.prefix(last + 1))
    }

    private func play(_ line: [Move], from start: Game) -> Game? {
        var game = start
        for move in line {
            guard let next = try? game.playing(move).game else { return nil }
            game = next
        }
        return game
    }

    // MARK: - How hard

    /// The shallowest search that already plays the solution and sees that it wins, and how many
    /// other moves look like wins two moves deep (a move and its reply, captures followed to the
    /// end) but are not.
    private func difficulty(_ game: Game, _ solution: Move, _ standing: Int) -> (depth: Int, decoys: Int) {
        func wins(_ score: Int) -> Bool { OnlyMoveRule.isMate(score) || score - standing >= rule.gain }
        let glance = scores(game, depth: min(2, depth)) ?? []
        let decoys = glance.filter { move, score in
            move != solution && (OnlyMoveRule.isMate(score) || score - standing >= rule.gain - 100)
        }.count
        let needed = (1..<depth).first { shallow in
            guard let scored = scores(game, depth: shallow),
                  let score = scored.first(where: { $0.move == solution })?.score else { return false }
            return wins(score) && scored.allSatisfy { $0.score <= score }
        }
        return (needed ?? depth, decoys)
    }

    // MARK: - Searching

    private func limits(_ depth: Int) -> Search.Limits {
        var limits = Search.Limits()
        limits.depth = depth
        limits.nodes = nodeLimit
        return limits
    }

    private func best(_ game: Game, depth: Int) -> Search.Result? {
        var random = SeededGenerator(seed: 1)
        return search.run(game, limits(depth), using: &random)
    }

    /// Nil if the search was cut short before every move was scored.
    private func scores(_ game: Game, depth: Int) -> [(move: Move, score: Int)]? {
        let scored = search.scores(game, limits(depth))
        return scored.count == game.position.legalMoves().count ? scored : nil
    }

    /// The static evaluation, for the side to move.
    private func standing(_ game: Game) -> Int {
        let total = search.evaluation.total(game.position.board())
        return game.sideToMove == .white ? total : -total
    }

    /// The pieces' worth, in hundredths of a pawn, for one side over the other.
    private func materialBalance(_ game: Game, for side: Side) -> Int {
        game.position.pieces.reduce(0) { sum, placed in
            let worth = (variant.kind(withID: placed.piece.kind)?.value ?? 0) * 100
            return placed.piece.side == side ? sum + worth : sum - worth
        }
    }
}
