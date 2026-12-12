package com.owlorchard.hexchess

import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/// Whole games between the CPU's two strongest levels, as `hexchess puzzles` plays them
/// (`HexChessKit/CommandLine/Puzzles.swift`), against what the Swift made of the same games.
///
/// ANDROID: no Swift test is the original of this one. `BenchTests` searches each position with a
/// new `Search`; a game is played by one, which remembers from move to move, and by `CPUPlayer`,
/// with its opening book and a careless level's seeded choices. The miner's games follow from a
/// seed, and its puzzles say where each game stood, so the Swift's puzzles tell whether the same
/// game was played here: every position below was reached there, a slip away from the game, after
/// that many moves.
///
/// Measured with `swift run -c release hexchess puzzles --games 6 --pool pool.json` on
/// 11 December 2026. As with the bench, a difference is a fault in the port.
class SamePlayTests {
  /// A puzzle the Swift's miner found: the game and how many moves in, the levels playing, the
  /// position (a move on from the game's), and its solution as the move list shows it.
  private class Mined(
    val game: Int, val ply: Int, val white: String, val black: String, val sideToMove: String,
    val whitePieces: String, val blackPieces: String, val solution: String,
  )

  private val glinski = Variant.glinski

  /// The miner's levels: the app's two strongest, with no deadline to speak of.
  private val miningLevels = listOf(CPULevel.hard, CPULevel.extraHard).map { level ->
    CPULevel(
      id = level.id, depth = minOf(level.depth, 5), thinkingTime = 600.seconds, carelessness = level.carelessness)
  }
  private val lastPly = 120
  private val seed = 1

  @Test fun theMinersGamesAreTheSwifts() = runBlocking {
    assertTrue(swift.isNotEmpty())
    for ((index, mined) in swift.groupBy { it.game }) {
      val random = SeededGenerator(seed = seed.toULong() * 1_000_003uL + index.toULong())
      val white = miningLevels.randomElement(using = random)!!
      val black = miningLevels.randomElement(using = random)!!
      assertEquals("game $index", mined[0].white + " v " + mined[0].black, white.id + " v " + black.id)
      val players = listOf(CPUPlayer(level = white, variant = glinski), CPUPlayer(level = black, variant = glinski))
      val finder = PuzzleFinder(glinski)

      var found = 0
      var game = Game(glinski)
      // The Swift's game goes on; here it need go no further than its last puzzle.
      while (game.outcome == null && game.moves.size < lastPly && found < mined.size) {
        for (puzzle in mined.filter { it.ply == game.moves.size }) {
          val where = "game $index after ${puzzle.ply} moves"
          // One of the moves that could be played here leads to the Swift's position.
          val start = game.position.legalMoves().map { game.position.applying(it) }.firstOrNull { position ->
            setup(position, Side.white) == puzzle.whitePieces && setup(position, Side.black) == puzzle.blackPieces
          }
          assertTrue("$where: the Swift's game stood elsewhere", start != null)
          assertEquals(where, puzzle.sideToMove, start!!.sideToMove.name)
          // And the puzzle there is the Swift's, set as the miner sets it: from its pieces alone.
          val alone = Game(
            glinski,
            from = Position(
              glinski, white = puzzle.whitePieces, black = puzzle.blackPieces, sideToMove = start.sideToMove))
          assertEquals(where, puzzle.solution, finder.puzzle(at = alone)?.let { notation(it) })
          found += 1
        }
        val player = players[if (game.sideToMove == Side.white) 0 else 1]
        val move = player.move(`in` = game, seed = random.next()) ?: break
        game = game.playing(move).game
      }
      assertEquals("game $index ended before the Swift's did", mined.size, found)
    }
  }

  /// One side's pieces like `"Kg1 Qe1 Pb1"`: king first, then by worth, a kind together
  /// (`PuzzleText.setup`).
  private fun setup(position: Position, side: Side): String =
    position.pieces(of = side).mapNotNull { placed -> glinski.kind(withID = placed.piece.kind)?.let { it to placed.cell } }
      .sortedWith(
        compareByDescending<Pair<PieceKind, Cell>> { if (it.first.isRoyal) 1 else 0 }
          .thenByDescending { it.first.value }.thenByDescending { it.first.id.rawValue }.thenBy { it.second.index })
      .joinToString(" ") { "${it.first.letter}${glinski.board.name(of = it.second)}" }

  private fun notation(puzzle: Puzzle): String {
    var game = puzzle.game
    return puzzle.line.joinToString(" ") { move ->
      game = game.playing(move).game
      game.lastMove!!.notation
    }
  }

  private val swift: List<Mined> = listOf(
    Mined(
      game = 0, ply = 47, white = "extraHard", black = "extraHard", sideToMove = "white",
      whitePieces = "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
      blackPieces = "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7",
      solution = "Qf9+ Bf10 Re10#"),
    Mined(
      game = 0, ply = 51, white = "extraHard", black = "extraHard", sideToMove = "white",
      whitePieces = "Kg2 Qf7 Re1 Ri1 Bk2 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
      blackPieces = "Kf10 Ql5 Rc6 Rg8 Bc4 Bf8 Pb5 Pd4 Pg6 Ph7",
      solution = "Qxg8+ Kf11 Qi8+ Rh9 Qxh9#"),
    Mined(
      game = 4, ply = 39, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Bf3 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qe2 Rg7 Bd5 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 39, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Bf3 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qe2 Rg7 Bc3 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxc3+ d5 Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 39, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Bf3 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qe2 Rg8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 39, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Bf3 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qe2 Rc8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 41, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Ki1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf3 Rg7 Bd5 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 41, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Ki1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf3 Rg7 Bc3 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxc3+ d5 Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 41, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Ki1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf3 Rg8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 41, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Ki1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf3 Rc8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 43, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf4 Rg7 Bd5 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 43, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf4 Rg7 Bc3 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxc3+ d5 Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 43, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf4 Rg8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 43, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh1 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf4 Rc8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 45, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh2 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf1 Rg7 Bd5 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 45, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh2 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf1 Rg7 Bc3 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxc3+ d5 Qxd5+ Kf11 Qf9#"),
    Mined(
      game = 4, ply = 45, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh2 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf1 Rg8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qxg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 45, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh2 Qb4 Ri2 Ng2 Nh6 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kg10 Qf1 Rc8 Bf9 Bh7 Nh9 Pb7 Pc7 Pd7 Pf5 Pf7 Pi7 Pk7",
      solution = "Qg8+ Kf11 Qxf9#"),
    Mined(
      game = 4, ply = 49, white = "hard", black = "hard", sideToMove = "white",
      whitePieces = "Kh2 Qd8 Ri2 Nf5 Ng2 Pb3 Pc2 Pd3 Pe4 Ph3 Pk1",
      blackPieces = "Kh9 Qf1 Rg7 Bh7 Ni6 Pb7 Pc7 Pd7 Pf7 Pi7 Pk7",
      solution = "Qf9+ Rg9 Ng7#"),
  )
}
