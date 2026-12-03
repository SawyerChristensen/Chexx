import HexChessCore

/// A position from a real game where one move wins and every other move is clearly worse: a tactic
/// to set as a puzzle. `PuzzleFinder` finds them.
package struct Puzzle: Sendable {
    package enum Goal: Hashable, Sendable {
        case mate(in: Int)
        /// In hundredths of a pawn, by the search's reckoning.
        case material(gain: Int)
    }

    /// Where it starts. Has no moves before this position.
    package let game: Game
    /// The solver's moves with the defender's best reply between each: 1, 3 or 5 moves.
    package let line: [Move]
    package let goal: Goal
    /// How far the search had to look, counting each side's moves, before it played the solution
    /// and saw that it wins.
    package let depthNeeded: Int
    /// Other moves that look like wins two moves deep (a move and its reply, captures followed to
    /// the end), but are not.
    package let decoys: Int

    package var solverMoves: Int { (line.count + 1) / 2 }
}

/// One move wins clearly, and every other move is clearly worse.
///
/// Scores are the search's, for the side to move. A win is a mate, or a gain of material over the
/// position as it stands (its static evaluation), so saving a piece that was under attack is not a
/// win. A second move that also wins makes two answers, so it rules the position out.
package struct OnlyMoveRule: Sendable {
    /// What the solution must gain, in hundredths of a pawn, unless it mates.
    package var gain = 300
    /// How much worse than the solution every other move must be.
    package var margin = 300
    /// The most any other move may gain.
    package var otherGain = 100

    package init() {}

    /// The one winning move, or nil if there is none, or more than one.
    /// - Parameters:
    ///   - scored: every legal move with its score.
    ///   - standing: the position's static evaluation for the side to move.
    package func winningMove(_ scored: [(move: Move, score: Int)], standing: Int) -> Move? {
        // A move that is forced is no puzzle.
        guard scored.count >= 2 else { return nil }
        let ranked = scored.sorted { $0.score > $1.score }
        let best = ranked[0].score, second = ranked[1].score
        guard Self.isMate(best) || best - standing >= gain else { return nil }
        guard !Self.isMate(second), second - standing <= otherGain, best - second >= margin else { return nil }
        return ranked[0].move
    }

    /// Further into the line: the one move that keeps the win. Once ahead, the solver may have
    /// several good moves; this asks only that one is clearly better than the rest.
    package func onlyMove(_ scored: [(move: Move, score: Int)]) -> Move? {
        let ranked = scored.sorted { $0.score > $1.score }
        guard let best = ranked.first else { return nil }
        guard let second = ranked.dropFirst().first else { return best.move }
        if Self.isMate(best.score) { return Self.isMate(second.score) ? nil : best.move }
        return best.score - second.score >= margin ? best.move : nil
    }

    /// A forced mate for the side to move.
    package static func isMate(_ score: Int) -> Bool { score > Score.surelyMate }

    /// Moves the side to move needs to mate, from a mate score.
    package static func movesToMate(_ score: Int) -> Int { (Score.mate - score + 1) / 2 }
}
