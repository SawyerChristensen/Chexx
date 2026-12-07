import HexChessCore

/// Looks for a forced checkmate with one answer in a position from a real game. For the
/// `hexchess puzzles` miner; the app does not use it.
///
/// A puzzle is made as Lichess makes its mates. Every move of the solver's but the last is the
/// only one that mates in time, so no right answer is ever marked wrong; the last may be any mate,
/// and the app takes any. The defender plays whatever holds out longest. `MateSolver` proves each
/// of these by trying every move.
package final class PuzzleFinder {
    /// The longest mate to look for, in the solver's moves.
    package var longest = 3

    private let solver: MateSolver
    private let variant: Variant

    package init(_ variant: Variant) {
        self.variant = variant
        solver = MateSolver(variant)
    }

    /// The puzzle that starts here, if there is one.
    package func puzzle(at game: Game) -> Puzzle? {
        guard game.outcome == nil else { return nil }
        let start = game.position
        // A mate in one is no puzzle, and with one on the board nothing longer is the answer.
        guard !solver.canMate(in: start, within: 1) else { return nil }

        for length in 2...max(2, longest) {
            let keys = solver.matingMoves(in: start, within: length)
            if keys.isEmpty { continue }
            // Two moves that mate are two answers.
            guard keys.count == 1, let line = line(from: start, key: keys[0].move, mateIn: length),
                  play(line, from: game)?.outcome == .checkmate(winner: game.sideToMove) else { return nil }
            return Puzzle(game: game, line: line, traits: traits(of: line, from: start))
        }
        return nil
    }

    /// Whether `puzzle(at:)` could find anything here: a quick look, for a miner with a great
    /// many positions to pass over. It lets through every mate in two, and a longer mate only if
    /// it starts with a check. One that starts quietly is rare, and proving that there is none
    /// takes a hundred times as long.
    package func mayHoldPuzzle(_ position: Position) -> Bool {
        if solver.canMate(in: position, within: 1) { return false }
        return solver.canMate(in: position, within: 2)
            || (longest > 2 && solver.canMate(in: position, within: longest, startingWithCheck: true))
    }

    /// The worth of the pieces of the side to move over the other side's, in pawns.
    package func lead(in position: Position) -> Int {
        material(position, of: position.sideToMove) - material(position, of: position.sideToMove.opponent)
    }

    // MARK: - The line

    /// The first move, then, while the mate is more than a move off, a reply that holds out as
    /// long as any and the one move that still mates in time; last, a reply and a mate.
    ///
    /// Nil if the solver has two good moves after every reply that holds out longest.
    private func line(from start: Position, key: Move, mateIn length: Int) -> [Move]? {
        var line = [key]
        var position = start.applying(key)
        var left = length - 1
        while left > 0 {
            let defences = position.legalMoves().map { reply in
                Defence(reply: reply, taken: worth(position[reply.to]), answers: solver.matingMoves(
                    in: position.applying(reply), within: left))
            }
            // Every answer the full length: a quicker mate means the reply gave in. With more
            // than a move to go, one answer only.
            let stubborn = defences.filter { defence in
                defence.answers.allSatisfy { $0.moves == left } && (left == 1 || defence.answers.count == 1)
            }
            // Of those, the reply that leaves the fewest mates, then the one that takes the most:
            // a piece offered is a piece taken.
            guard let best = stubborn.min(by: { a, b in
                (a.answers.count, -a.taken) < (b.answers.count, -b.taken)
            }), let answer = best.answers.first?.move else { return nil }
            line += [best.reply, answer]
            position = position.applying(best.reply).applying(answer)
            left -= 1
        }
        return line
    }

    private struct Defence {
        let reply: Move
        /// The worth of what the reply takes.
        let taken: Int
        /// The solver's moves that then mate in time.
        let answers: [(move: Move, moves: Int)]
    }

    private func play(_ line: [Move], from start: Game) -> Game? {
        var game = start
        for move in line {
            guard let next = try? game.playing(move).game else { return nil }
            game = next
        }
        return game
    }

    // MARK: - What kind of puzzle

    private func traits(of line: [Move], from start: Position) -> Puzzle.Traits {
        let key = line[0]
        let defender = start.sideToMove.opponent
        let choices = start.legalMoves()
        let replies = start.applying(key).legalMoves()

        var traits = Puzzle.Traits()
        traits.choices = choices.count
        traits.tries = choices.filter { $0 != key && start.applying($0).isInCheck }.count
        traits.defences = replies.count
        traits.keyPiece = start[key.from].flatMap { variant.kind(withID: $0.kind) }?.letter ?? "?"
        traits.keyIsOffered = replies.contains { $0.to == key.to }
        traits.lead = lead(in: start)
        traits.defenderMaterial = material(start, of: defender)

        var position = start
        for (ply, move) in line.enumerated() {
            let next = position.applying(move)
            if ply.isMultiple(of: 2), ply < line.count - 1 {
                // By what the defender lost, so that a pawn taken in passing counts.
                let takes = material(position, of: defender) - material(next, of: defender)
                if ply == 0 { (traits.keyChecks, traits.keyTakes) = (next.isInCheck, takes) }
                if !next.isInCheck, takes == 0 { traits.quietMoves += 1 }
            } else if !ply.isMultiple(of: 2), move.to == line[ply - 1].to {
                traits.sacrifices += 1
            }
            position = next
        }
        return traits
    }

    private func worth(_ piece: Piece?) -> Int {
        piece.flatMap { variant.kind(withID: $0.kind) }?.value ?? 0
    }

    private func material(_ position: Position, of side: Side) -> Int {
        position.pieces(of: side).reduce(0) { $0 + worth($1.piece) }
    }
}
