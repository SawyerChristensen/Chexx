package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class GameTests {
  private val glinski = Variant.glinski

  private fun game(white: String, black: String, toMove: Side = Side.white): Game =
    Game(glinski, from = Position(glinski, white = white, black = black, sideToMove = toMove))

  private fun refused(play: () -> Unit) {
    assertThrows(Game.IllegalMove::class.java) { play() }
  }

  // MARK: - The start

  @Test fun startsLikeGlinskis() {
    val game = Game(glinski)
    assertEquals(18, game.position.pieces(of = Side.white).size)
    assertEquals(18, game.position.pieces(of = Side.black).size)
    assertEquals(glinski.board.cell(named = "g1"), game.position.royalCell(of = Side.white))
    assertEquals(glinski.board.cell(named = "g10"), game.position.royalCell(of = Side.black))
    assertEquals(Side.white, game.sideToMove)
    assertNull(game.outcome)
    assertFalse(game.position.isInCheck)
  }

  @Test fun refusesIllegalMoves() {
    refused { Game(glinski).playing("a1 a2") }
    refused { Game(glinski).playing("g10 h9") }
    refused { Game(glinski).playing("e1 e10") }
  }

  @Test fun playingLeavesTheOriginalGameAlone() {
    val game = Game(glinski)
    val after = game.playing("b1 b2")
    assertTrue(game.moves.isEmpty() && after.moves.size == 1)
    assertEquals(Position(glinski), game.position)
  }

  @Test fun replayingReachesTheSamePosition() {
    var last = Game(glinski)
    Game.random(glinski, seed = 3uL, plies = 100) { last = it }
    val replayed = Game(glinski, replaying = last.moves)
    assertEquals(last.position, replayed.position)
    assertEquals(last.records, replayed.records)
    assertEquals(last.outcome, replayed.outcome)
  }

  // MARK: - Check

  @Test fun reportsChecks() {
    val start = game(white = "Ka1 Qf1", black = "Kg10")
    val (after, events) = start.playing(glinski.move("f1 g1"))
    val queen = glinski.board.cell(named = "g1")!!
    assertEquals(listOf(queen), after.lastMove?.checkers)
    assertEquals("Qg1+", after.lastMove?.notation)
    assertEquals(1, after.tally.timesInCheck(Side.black))
    assertEquals(0, after.tally.timesInCheck(Side.white))
    assertEquals(2, events.size)
    assertEquals(GameEvent.check(Side.black, from = listOf(queen)), events.last())
  }

  @Test fun aPinnedPieceStaysOnItsLine() {
    val position = Position(glinski, white = "Kf1 Nf3 Rg3", black = "Kl6 Rf8 Bk1")
    assertEquals(emptyList<String>(), position.destinations(glinski, from = "f3"))
  }

  // MARK: - Endings

  @Test fun checkmate() {
    val start = game(white = "Kg8 Qb1", black = "Kg10 Pa6")
    val mates = start.position.legalMoves().filter { move ->
      val after = start.position.applying(move)
      after.isInCheck && !after.hasLegalMove
    }
    val mate = mates.first()
    val (after, events) = start.playing(mate)
    assertEquals(Outcome.checkmate(winner = Side.white), after.outcome)
    assertEquals(GameEvent.ended(Outcome.checkmate(winner = Side.white)), events.last())
    assertEquals(true, after.lastMove?.notation?.endsWith("#"))
    refused { after.playing("a6 a5") }
  }

  @Test fun stalemateIsScoredForTheSideThatGaveIt() {
    val stalemated = Fixtures.v1Games.first { it.status == "stalemate" }
    val game = Game(glinski, trusting = stalemated.moves)
    val side = (game.outcome as Outcome.stalemate).by
    assertEquals(game.sideToMove.opponent, side)
    assertEquals(0.75, glinski.score(of = side, `for` = Outcome.stalemate(by = side)), 0.0)
    assertEquals(0.25, glinski.score(of = side.opponent, `for` = Outcome.stalemate(by = side)), 0.0)
    assertEquals(0.5, Variant.bishopPawns.score(of = side, `for` = Outcome.stalemate(by = side)), 0.0)
  }

  /// 1.x did not count the starting position, so this took a fourth visit.
  @Test fun thirdRepetitionDrawsCountingTheStart() {
    val shuffle = listOf("g1 h1", "g10 h9", "h1 g1", "h9 g10")
    var game = game(white = "Kg1 Pa1", black = "Kg10 Pa6")
    for (move in shuffle + shuffle.dropLast(1)) game = game.playing(move)
    assertNull(game.outcome)
    game = game.playing(shuffle[3])
    assertEquals(Outcome.repetition, game.outcome)
  }

  /// 1.x never drew a game while a king was in check.
  @Test fun perpetualCheckIsADraw() {
    val cycle = listOf("c2 b2", "a3 a4", "b2 c2", "a4 a3")
    var game = game(white = "Ka1 Qc2", black = "Ka3 Qa6 Rl1 Pb6")
    for (move in cycle + cycle) game = game.playing(move)
    assertEquals(Outcome.repetition, game.outcome)
    assertEquals(4, game.tally.timesInCheck(Side.black))
  }

  @Test fun fiftyQuietMovesEachIsADraw() {
    val random = SeededGenerator(seed = 5uL)
    var game = game(white = "Kg1 Rf1", black = "Kg10 Ra6")
    while (game.outcome == null) {
      val quiet = game.position.legalMoves().filter { move ->
        val after = game.position.applying(move)
        game.position[move.to] == null && after.hasLegalMove && game.tally.occurrences(of = after) < 2
      }
      game = game.playing(quiet.randomElement(using = random)!!).game
    }
    assertEquals(Outcome.quietMoveLimit, game.outcome)
    assertEquals(100, game.moves.size)
  }

  @Test fun aVariantWithoutAQuietMoveLimitPlaysOn() {
    assertNull(Variant.bishopPawns.draws.quietMoveLimit)
    assertEquals(50, Variant.glinski.draws.quietMoveLimit)
  }

  // MARK: - Ended by its players

  @Test fun aGameGivenUpIsWonByTheOtherSideAndTakesNoMoreMoves() {
    val game = Game(glinski).playing("b1 b2")
    val (resigned, events) = game.ended(Outcome.resignation(winner = Side.white))!!

    assertEquals(Outcome.resignation(winner = Side.white), resigned.outcome)
    assertEquals(listOf<GameEvent>(GameEvent.ended(Outcome.resignation(winner = Side.white))), events)
    assertEquals("the board is as it was left", game.moves, resigned.moves)
    assertEquals(Side.white, glinski.winner(of = Outcome.resignation(winner = Side.white)))
    assertEquals(1.0, glinski.score(of = Side.white, `for` = Outcome.resignation(winner = Side.white)), 0.0)
    assertEquals(0.0, glinski.score(of = Side.black, `for` = Outcome.resignation(winner = Side.white)), 0.0)
    refused { resigned.playing("g10 h9") }
    // Nor one played on trust, as an opponent's is, which may go on past a draw by rule.
    refused { resigned.playing(trusting = glinski.move("g10 h9")) }
    assertNull("a game ends once", resigned.ended(Outcome.agreement))
  }

  @Test fun aDrawAgreedIsAHalfEach() {
    val (drawn, events) = Game(glinski).ended(Outcome.agreement)!!

    assertEquals(Outcome.agreement, drawn.outcome)
    assertEquals(listOf<GameEvent>(GameEvent.ended(Outcome.agreement)), events)
    assertNull(glinski.winner(of = Outcome.agreement))
    assertEquals(0.5, glinski.score(of = Side.white, `for` = Outcome.agreement), 0.0)
    assertEquals(0.5, glinski.score(of = Side.black, `for` = Outcome.agreement), 0.0)
  }

  /// Mate, stalemate and the two draws by rule come from the moves alone.
  @Test fun onlyThePlayersEndsAreTheirsToMake() {
    val game = Game(glinski)
    val onTheBoard = listOf(
      Outcome.checkmate(winner = Side.white), Outcome.stalemate(by = Side.black), Outcome.quietMoveLimit,
      Outcome.repetition)
    for (outcome in onTheBoard) {
      assertTrue(outcome.isOnTheBoard)
      assertNull(game.ended(outcome))
    }
    assertFalse(Outcome.resignation(winner = Side.black).isOnTheBoard)
    assertFalse(Outcome.agreement.isOnTheBoard)
  }

  // MARK: - Variants

  @Test fun everyVariantHasItsOwnPermanentName() {
    assertEquals(Variant.all.size, Variant.all.map { it.id }.toSet().size)
    assertEquals(Variant.ID("glinski"), Variant.withID("glinski")?.id)
    for (variant in Variant.all) {
      assertNull(Game(variant).outcome)
      assertEquals(variant.pieces.size, variant.pieces.map { it.letter }.toSet().size)
      assertEquals(variant.pieces.size, variant.pieces.map { it.name }.toSet().size)
    }
  }
}
