import HexChessCore

/// A position where one move, and only one, forces checkmate in two moves or three: a puzzle to
/// set. `PuzzleFinder` finds them.
package struct Puzzle: Sendable {
    /// Where it starts.
    package let game: Game
    /// The solver's moves with the defender's reply between each: three moves for a mate in two,
    /// five for a mate in three. The last is checkmate.
    package let line: [Move]
    package let traits: Traits

    /// How many moves the solver makes.
    package var mateIn: Int { (line.count + 1) / 2 }

    /// What makes a puzzle easy or hard, plain or pretty. The miner chooses by these.
    package struct Traits: Hashable, Sendable {
        /// Legal first moves.
        package var choices = 0
        /// Other first moves that give check, and so tempt, but do not mate in time.
        package var tries = 0
        /// The defender's legal replies to the first move.
        package var defences = 0
        /// The first move gives check, as most do.
        package var keyChecks = false
        /// The worth of what the first move takes, in pawns. Taking the queen is what anyone
        /// tries first.
        package var keyTakes = 0
        /// The letter of the piece that makes the first move.
        package var keyPiece: Character = "?"
        /// The piece that makes the first move can be taken where it lands.
        package var keyIsOffered = false
        /// The solver's moves before the last that neither check nor take: the hardest to see.
        package var quietMoves = 0
        /// The solver's pieces that the defender takes, in this line, the move after they moved.
        package var sacrifices = 0
        /// The worth of the solver's pieces over the defender's, in pawns.
        package var lead = 0
        /// The worth of the defender's pieces, in pawns.
        package var defenderMaterial = 0

        package init() {}
    }
}
