package com.owlorchard.hexchess

/// Looks for a forced checkmate with one answer in a position from a real game. For the
/// `hexchess puzzles` miner; the app does not use it.
///
/// A puzzle is made as Lichess makes its mates. Every move of the solver's but the last is the
/// only one that mates in time, so no right answer is ever marked wrong; the last may be any mate,
/// and the app takes any. The defender plays whatever holds out longest. `MateSolver` proves each
/// of these by trying every move.
class PuzzleFinder(private val variant: Variant) {
  /// The longest mate to look for, in the solver's moves.
  var longest = 3

  private val solver = MateSolver(variant)

  /// The puzzle that starts here, if there is one.
  fun puzzle(at: Game): Puzzle? {
    val game = at
    if (game.outcome != null) return null
    val start = game.position
    // A mate in one is no puzzle, and with one on the board nothing longer is the answer.
    if (solver.canMate(`in` = start, within = 1)) return null

    for (length in 2..maxOf(2, longest)) {
      val keys = solver.matingMoves(`in` = start, within = length)
      if (keys.isEmpty()) continue
      // Two moves that mate are two answers.
      if (keys.size != 1) return null
      val line = line(from = start, key = keys[0].move, mateIn = length) ?: return null
      if (play(line, from = game)?.outcome != Outcome.checkmate(winner = game.sideToMove)) return null
      return Puzzle(game = game, line = line, traits = traits(of = line, from = start))
    }
    return null
  }

  /// Whether `puzzle(at:)` could find anything here: a quick look, for a miner with a great
  /// many positions to pass over. It lets through every mate in two, and a longer mate only if
  /// it starts with a check. One that starts quietly is rare, and proving that there is none
  /// takes a hundred times as long.
  fun mayHoldPuzzle(position: Position): Boolean {
    if (solver.canMate(`in` = position, within = 1)) return false
    return solver.canMate(`in` = position, within = 2) ||
      (longest > 2 && solver.canMate(`in` = position, within = longest, startingWithCheck = true))
  }

  /// The worth of the pieces of the side to move over the other side's, in pawns.
  fun lead(`in`: Position): Int {
    val position = `in`
    return material(position, of = position.sideToMove) - material(position, of = position.sideToMove.opponent)
  }

  // MARK: - The line

  /// The first move, then, while the mate is more than a move off, a reply that holds out as
  /// long as any and the one move that still mates in time; last, a reply and a mate.
  ///
  /// Nil if the solver has two good moves after every reply that holds out longest.
  private fun line(from: Position, key: Move, mateIn: Int): List<Move>? {
    val line = mutableListOf(key)
    var position = from.applying(key)
    var left = mateIn - 1
    while (left > 0) {
      val defences = position.legalMoves().map { reply ->
        Defence(
          reply = reply, taken = worth(position[reply.to]),
          answers = solver.matingMoves(`in` = position.applying(reply), within = left))
      }
      // Every answer the full length: a quicker mate means the reply gave in. With more
      // than a move to go, one answer only.
      val stubborn = defences.filter { defence ->
        defence.answers.all { it.moves == left } && (left == 1 || defence.answers.size == 1)
      }
      // Of those, the reply that leaves the fewest mates, then the one that takes the most:
      // a piece offered is a piece taken. The first of equals, as Swift's `min(by:)`.
      var best: Defence? = null
      for (defence in stubborn) {
        if (best == null || defence.answers.size < best.answers.size ||
          (defence.answers.size == best.answers.size && -defence.taken < -best.taken)
        ) {
          best = defence
        }
      }
      val answer = best?.answers?.firstOrNull()?.move ?: return null
      line += listOf(best!!.reply, answer)
      position = position.applying(best.reply).applying(answer)
      left -= 1
    }
    return line
  }

  private class Defence(
    val reply: Move,
    /// The worth of what the reply takes.
    val taken: Int,
    /// The solver's moves that then mate in time.
    val answers: List<MateSolver.Mating>,
  )

  private fun play(line: List<Move>, from: Game): Game? {
    var game = from
    for (move in line) {
      game = try {
        game.playing(move).game
      } catch (_: Game.IllegalMove) {
        return null
      }
    }
    return game
  }

  // MARK: - What kind of puzzle

  private fun traits(of: List<Move>, from: Position): Puzzle.Traits {
    val line = of
    val start = from
    val key = line[0]
    val defender = start.sideToMove.opponent
    val choices = start.legalMoves()
    val replies = start.applying(key).legalMoves()

    val traits = Puzzle.Traits()
    traits.choices = choices.size
    traits.tries = choices.count { it != key && start.applying(it).isInCheck }
    traits.defences = replies.size
    traits.keyPiece = start[key.from]?.let { variant.kind(withID = it.kind) }?.letter ?: '?'
    traits.keyIsOffered = replies.any { it.to == key.to }
    traits.lead = lead(`in` = start)
    traits.defenderMaterial = material(start, of = defender)

    var position = start
    for ((ply, move) in line.withIndex()) {
      val next = position.applying(move)
      if (ply % 2 == 0 && ply < line.size - 1) {
        // By what the defender lost, so that a pawn taken in passing counts.
        val takes = material(position, of = defender) - material(next, of = defender)
        if (ply == 0) {
          traits.keyChecks = next.isInCheck
          traits.keyTakes = takes
        }
        if (!next.isInCheck && takes == 0) traits.quietMoves += 1
      } else if (ply % 2 != 0 && move.to == line[ply - 1].to) {
        traits.sacrifices += 1
      }
      position = next
    }
    return traits
  }

  private fun worth(piece: Piece?): Int = piece?.let { variant.kind(withID = it.kind) }?.value ?: 0

  private fun material(position: Position, of: Side): Int =
    position.pieces(of = of).sumOf { worth(it.piece) }
}
