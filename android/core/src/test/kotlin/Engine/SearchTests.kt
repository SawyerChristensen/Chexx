package com.owlorchard.hexchess

import com.owlorchard.hexchess.EngineFixtures.playing
import com.owlorchard.hexchess.EngineFixtures.randomGames
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.TimeSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SearchTests {
  private val glinski = Variant.glinski

  private fun game(white: String, black: String, toMove: Side = Side.white): Game =
    Game(glinski, from = Position(glinski, white = white, black = black, sideToMove = toMove))

  private fun best(game: Game, depth: Int, seed: ULong = 1uL): Search.Result? {
    val random = SeededGenerator(seed = seed)
    val limits = Search.Limits()
    limits.depth = depth
    return Search(game.variant).run(game, limits, using = random)
  }

  /// 1.x could not see checkmate: Hard found 1 of these 60, Medium 14.
  @Test fun findsEveryMateInOne() {
    val positions = matesInOne(60)
    assertEquals(60, positions.size)
    for (depth in 1..4) {
      val found = positions.filter { game ->
        val move = best(game, depth = depth)!!.move
        isMate(game.playing(move).game)
      }
      assertEquals("at depth $depth", 60, found.size)
    }
  }

  @Test fun avoidsBeingMatedWhenItCan() {
    var checked = 0
    for (game in matesInOne(60)) {
      // Step back to before the blunder, and see whether the CPU would make it.
      val before = Game(glinski, replaying = game.moves.dropLast(1))
      val canEscape = before.position.legalMoves().any { move ->
        val after = before.playing(move).game
        after.outcome == null && !allowsMate(after)
      }
      if (!canEscape) continue
      val move = best(before, depth = 3)!!.move
      assertFalse(allowsMate(before.playing(move).game))
      checked += 1
    }
    assertTrue(checked > 30)
  }

  @Test fun findsMateInTwo() {
    val result = best(game(white = "Ka1 Qf1 Rb1", black = "Kf11"), depth = 6)!!
    assertTrue(result.score > 29_000)
  }

  /// The horizon effect: a queen taking a defended pawn looks good until the recapture.
  @Test fun doesNotGrabADefendedPawn() {
    val start = game(white = "Ka1 Qf1", black = "Kl6 Pf6 Rf9")
    val move = best(start, depth = 1)!!.move
    assertNotEquals("f6", glinski.board.name(of = move.to))
  }

  @Test fun wouldRatherMateThanStalemate() {
    val start = game(white = "Kg8 Qb1", black = "Kg10")
    val result = best(start, depth = 5)!!
    assertTrue(result.score > 29_000)
  }

  /// In Gliński's game the side giving stalemate scores three quarters.
  @Test fun stalemateIsWorthSomethingInBetween() {
    assertEquals(200, Score.forResult(0.75))
    assertEquals(0, Score.forResult(0.5))
    assertEquals(-200, Score.forResult(0.25))
  }

  @Test fun aLosingSideTakesADraw() {
    val cycle = listOf("c2 b2", "a3 a4", "b2 c2", "a4 a3")
    var game = game(white = "Ka1 Qc2", black = "Ka3 Qa6 Rl1 Pb6 Qb7 Qc8")
    for (move in cycle) game = game.playing(move)
    val result = best(game, depth = 4)!!
    assertTrue(result.score >= 0)
  }

  // MARK: - The search itself

  @Test fun playsWholeGamesInEveryVariant() {
    for (variant in EngineFixtures.testVariants) {
      val random = SeededGenerator(seed = 4uL)
      val search = Search(variant)
      var game = Game(variant)
      while (game.outcome == null && game.moves.size < 60) {
        val limits = Search.Limits()
        limits.depth = 3
        val result = search.run(game, limits, using = random)!!
        // Three moves ahead, even with checks and captures followed further, is not much work.
        assertTrue("${variant.id.rawValue}: ${result.nodes} nodes", result.nodes < 300_000)
        game = game.playing(result.move).game
      }
      assertTrue(variant.id.rawValue, game.moves.size > 10)
    }
  }

  @Test fun leavesTheBoardAsItFoundIt() {
    val random = SeededGenerator(seed = 2uL)
    val search = Search(glinski)
    randomGames(glinski, seed = 8uL, plies = 30) { game ->
      for (nodes in listOf(1L, 50L, 3_000L)) {
        val limits = Search.Limits()
        limits.nodes = nodes
        search.run(game, limits, using = random)
        assertEquals(game.position, Position(search.board))
        assertEquals(game.position.hash, Position(search.board).hash)
      }
    }
  }

  @Test fun theRunningScoreMatchesOneCountedAfresh() {
    val evaluation = Evaluation(glinski)
    var total = evaluation.total(Position(glinski).board())
    assertEquals(0, total)
    randomGames(glinski, seed = 12uL, plies = 150) { game ->
      val last = game.lastMove ?: return@randomGames
      val board = Game(glinski, replaying = game.moves.dropLast(1)).position.board()
      val undo = board.make(last.move)
      total += evaluation.change(undo, board)
      assertEquals(evaluation.total(game.position.board()), total)
    }
  }

  /// Skipping moves that cannot matter must not change what the position is worth.
  @Test fun agreesWithScoringEveryMove() {
    for (depth in 1..2) {
      randomGames(glinski, seed = 21uL, plies = 60) { game ->
        if (game.moves.size % 6 != 0 || game.outcome != null) return@randomGames
        val result = best(game, depth = depth)!!
        val limits = Search.Limits()
        limits.depth = depth
        val scores = Search(glinski).scores(game, limits)
        assertEquals(scores.maxOf { it.score }, result.score)
      }
    }
  }

  /// Games that reached positions with many captures and checks, where following every one took
  /// longer than the CPU had.
  @Test fun wildPositionsDoNotRunAway() {
    val games = listOf(
      "14-16 48-68 21-43 76-75 42-62 39-48 30-42 84-82 63-65 69-47 40-63 75-74 65-74 29-11 43-14 67-65 42-53 50-74 53-31 36-34 54-56 11-29 63-79 12-11 71-73 19-17 62-81 11-10 81-86",
      "30-15 49-58 41-74 57-56 74-88 84-83 13-43 60-59 71-73 19-17 63-65 69-38 65-56 77-69 33-34 69-84 54-55 67-65 15-54 59-77 6-7 48-57 23-24 76-74 14-16 58-19 24-25 36-35 7-8 39-1 21-7 1-7",
      "42-22 84-83 70-43 48-68 41-32 67-65 44-45 77-90 63-64 90-89 30-42 29-18 33-35 69-38 21-33 57-56 45-56 89-87 43-53 87-88 61-72 88-87 54-55 87-81 14-16 68-75 13-15 20-29 56-46 83-82",
      "70-62 50-38 78-79 77-68 23-24 39-18 40-23 69-47 79-80 84-82 30-22 57-55 63-65 18-45 71-73 27-25 80-81 19-17 73-74 76-75 74-82 12-10 23-10 17-16 62-53 20-18 22-43 18-19 10-19 16-24 51-30 38-27 82-75 27-35 75-76 35-44 53-51",
    )
    for (text in games) {
      val moves = text.split(" ").map { pair ->
        val cells = pair.split("-").map { Cell(index = it.toInt()) }
        Move(from = cells[0], to = cells[1])
      }
      val game = Game(glinski, replaying = moves)
      val result = best(game, depth = 2)!!
      assertTrue("${result.nodes} nodes", result.nodes < 60_000)
      val limits = Search.Limits()
      limits.depth = 2
      val search = Search(glinski)
      search.scores(game, limits)
      assertTrue("${search.nodes} nodes", search.nodes < 600_000)
    }
  }

  @Test fun stopsAtItsDeadline() {
    val random = SeededGenerator(seed = 1uL)
    val limits = Search.Limits()
    limits.deadline = TimeSource.Monotonic.markNow() + 100.milliseconds
    val start = TimeSource.Monotonic.markNow()
    Search(glinski).run(Game(glinski), limits, using = random)
    assertTrue(start.elapsedNow() < 600.milliseconds)
  }

  // MARK: - Helpers

  private fun matesInOne(count: Int): List<Game> {
    val found = mutableListOf<Game>()
    var seed = 0uL
    while (found.size < count && seed < 4_000uL) {
      seed += 1uL
      randomGames(glinski, seed = seed, plies = 120) { game ->
        if (found.size < count && game.outcome == null && allowsMate(game) &&
          found.lastOrNull()?.moves?.take(10) != game.moves.take(10)
        ) {
          found.add(game)
        }
      }
    }
    return found
  }

  private fun allowsMate(game: Game): Boolean = game.position.legalMoves().any { move ->
    val after = game.position.applying(move)
    after.isInCheck && !after.hasLegalMove
  }

  private fun isMate(game: Game): Boolean = game.outcome is Outcome.checkmate
}
