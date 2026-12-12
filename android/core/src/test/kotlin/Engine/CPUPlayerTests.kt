package com.owlorchard.hexchess

import com.owlorchard.hexchess.EngineFixtures.playing
import java.util.Collections
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CPUPlayerTests {
  private val glinski = Variant.glinski

  /// The one fault no other test here would notice: the move played is the same either way, and
  /// the board freezes while the CPU thinks.
  ///
  /// ANDROID: a unit test has no main thread, so the thread that asks stands for it: the search
  /// must run on another.
  @Test fun searchesOffTheMainThread() = runBlocking {
    val asking = Thread.currentThread()
    val wereMain = Collections.synchronizedList(mutableListOf<Boolean>())
    val cpu = CPUPlayer(level = CPULevel.hard, variant = glinski) { wereMain.add(Thread.currentThread() === asking) }
    val game = Game(glinski).playing("b1 b2", "c7 c6")

    assertNotNull(cpu.move(`in` = game))
    // Stop here if it failed: pondering on the asking thread would never let this test continue.
    assertEquals(listOf(false), wereMain.toList())

    val pondering = launch { cpu.ponder(on = game) }
    delay(50.milliseconds)
    pondering.cancelAndJoin()

    assertEquals(listOf(false, false), wereMain.toList())
  }

  @Test fun ponderingStopsWhenCancelledAndTheMoveFollows() = runBlocking {
    val cpu = CPUPlayer(level = CPULevel.medium, variant = glinski)
    val game = Game(glinski).playing("b1 b2", "c7 c6")
    val pondering = launch { cpu.ponder(on = game) }
    delay(200.milliseconds)

    val start = TimeSource.Monotonic.markNow()
    pondering.cancel()
    assertNotNull(cpu.move(`in` = game))
    assertTrue(start.elapsedNow() < 1.seconds)
  }

  @Test fun aCancelledRequestPlaysNothing() = runBlocking {
    val cpu = CPUPlayer(level = CPULevel.extraHard, variant = glinski)
    val game = Game(glinski).playing("b1 b2", "c7 c6")
    // What the request came back with: a cancelled coroutine's own value is never handed on.
    val answer = CompletableDeferred<Move?>()
    val request = launch {
      try {
        delay(10.seconds)
      } catch (_: CancellationException) {
      }
      answer.complete(cpu.move(`in` = game))
    }
    delay(20.milliseconds)
    request.cancel()
    assertNull(answer.await())
  }

  @Test fun ponderingDoesNotConfuseTheSides() = runBlocking {
    // In 1.x, scores remembered while pondering were read back with the wrong sign.
    val game = Game(
      glinski, from = Position(glinski, white = "Ka1 Qf1 Pf4", black = "Kl6 Rf9 Pf6", sideToMove = Side.white))
    val cpu = CPUPlayer(level = CPULevel.hard, variant = glinski)
    val pondering = launch { cpu.ponder(on = game) }
    delay(300.milliseconds)
    pondering.cancel()
    val after = game.playing("f1 f3")
    val move = cpu.move(`in` = after)!!
    assertTrue(after.position.legalMoves().contains(move))
    assertNotEquals(glinski.board.cell(named = "f4"), move.to)
  }

  @Test fun everyLevelPlaysLegalMoves() = runBlocking {
    for (level in CPULevel.all) {
      val quick = CPULevel(
        id = level.id, depth = minOf(level.depth, 3), thinkingTime = 100.milliseconds,
        carelessness = level.carelessness)
      val cpu = CPUPlayer(level = quick, variant = glinski)
      var game = Game(glinski)
      while (game.outcome == null && game.moves.size < 30) {
        val move = cpu.move(`in` = game)!!
        game = game.playing(move).game
      }
    }
  }

  @Test fun aFinishedGameHasNoMove() = runBlocking {
    val mated = EngineFixtures.v1Games.first { it.status == "checkmate" }
    val game = Game(glinski, trusting = mated.moves)
    assertNull(CPUPlayer(level = CPULevel.easy, variant = glinski).move(`in` = game))
  }

  @Test fun levelNamesArePermanent() {
    assertEquals(listOf("easy", "medium", "hard", "extraHard"), CPULevel.all.map { it.id })
    assertEquals(CPULevel.extraHard, CPULevel.withID("extraHard"))
    assertNull(CPULevel.withID("impossible"))
  }

  @Test fun carelessLevelsOverlookMoves() = runBlocking {
    for ((carelessness, mated) in listOf(0 to 40..40, 50 to 8..32, 100 to 0..30)) {
      val game = Game(glinski, from = Position(glinski, white = "Kg8 Qb1", black = "Kg10 Pa6"))
      val mates = game.position.legalMoves().filter { move ->
        val after = game.position.applying(move)
        after.isInCheck && !after.hasLegalMove
      }
      assertEquals(1, mates.size)
      val cpu = CPUPlayer(
        level = CPULevel(id = "test", depth = 1, thinkingTime = 5.seconds, carelessness = carelessness),
        variant = glinski)
      val random = SeededGenerator(seed = 1uL)
      var count = 0
      for (unused in 0 until 40) {
        val move = cpu.move(`in` = game, seed = random.next())!!
        assertTrue(game.position.legalMoves().contains(move))
        if (mates.contains(move)) count += 1
      }
      assertTrue("carelessness $carelessness: $count mates", count in mated)
    }
  }

  /// With no time at all it still plays something.
  @Test fun noTimeIsStillAMove() = runBlocking {
    for (carelessness in listOf(0, 50)) {
      val cpu = CPUPlayer(
        level = CPULevel(id = "test", depth = 9, thinkingTime = Duration.ZERO, carelessness = carelessness),
        variant = glinski)
      val game = Game(glinski).playing("b1 b2", "c7 c6")
      assertNotNull(cpu.move(`in` = game))
    }
  }

  // MARK: - Opening

  @Test fun whiteOpensWithACentralPawn() {
    val random = SeededGenerator(seed = 1uL)
    val seen = mutableSetOf<String>()
    for (unused in 0 until 200) {
      val move = OpeningBook.move(`for` = Game(glinski), using = random)!!
      seen.add(name(move))
    }
    assertEquals(setOf("e4 e5", "e4 e6", "f5 f6", "g4 g5", "g4 g6"), seen)
  }

  @Test fun blackMirrorsAPawnsFirstPush() {
    for ((white, black) in listOf("b1 b2" to "b7 b6", "b1 b3" to "b7 b5", "k1 k3" to "k7 k5", "h3 h4" to "h7 h6")) {
      val random = SeededGenerator(seed = 1uL)
      val game = Game(glinski).playing(white)
      val reply = OpeningBook.move(`for` = game, using = random)!!
      assertEquals(black, name(reply))
    }
  }

  @Test fun otherwiseThereIsNoBookMove() {
    val random = SeededGenerator(seed = 1uL)
    // Black's own pawn is in the way of nothing here, but f7 is blocked by White's.
    assertNull(OpeningBook.move(`for` = Game(glinski).playing("f5 f6"), using = random))
    assertNull(OpeningBook.move(`for` = Game(glinski).playing("g1 h2"), using = random))
    assertNull(OpeningBook.move(`for` = Game(glinski).playing("b1 b2", "b7 b6"), using = random))
    assertNull(OpeningBook.move(`for` = Game(EngineFixtures.large), using = random))
  }

  private fun name(move: Move): String {
    val board = Variant.glinski.board
    return "${board.name(of = move.from)} ${board.name(of = move.to)}"
  }
}
