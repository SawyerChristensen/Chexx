package com.owlorchard.hexchess

/// A position where one move, and only one, forces checkmate in two moves or three: a puzzle to
/// set. `PuzzleFinder` finds them.
data class Puzzle(
  /// Where it starts.
  val game: Game,
  /// The solver's moves with the defender's reply between each: three moves for a mate in two,
  /// five for a mate in three. The last is checkmate.
  val line: List<Move>,
  val traits: Traits,
) {
  /// How many moves the solver makes.
  val mateIn: Int get() = (line.size + 1) / 2

  /// What makes a puzzle easy or hard, plain or pretty. The miner chooses by these.
  data class Traits(
    /// Legal first moves.
    var choices: Int = 0,
    /// Other first moves that give check, and so tempt, but do not mate in time.
    var tries: Int = 0,
    /// The defender's legal replies to the first move.
    var defences: Int = 0,
    /// The first move gives check, as most do.
    var keyChecks: Boolean = false,
    /// The worth of what the first move takes, in pawns. Taking the queen is what anyone
    /// tries first.
    var keyTakes: Int = 0,
    /// The letter of the piece that makes the first move.
    var keyPiece: Char = '?',
    /// The piece that makes the first move can be taken where it lands.
    var keyIsOffered: Boolean = false,
    /// The solver's moves before the last that neither check nor take: the hardest to see.
    var quietMoves: Int = 0,
    /// The solver's pieces that the defender takes, in this line, the move after they moved.
    var sacrifices: Int = 0,
    /// The worth of the solver's pieces over the defender's, in pawns.
    var lead: Int = 0,
    /// The worth of the defender's pieces, in pawns.
    var defenderMaterial: Int = 0,
  )
}
