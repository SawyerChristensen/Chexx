package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BoardInteractionTests {
  private val game = Game(Variant.glinski)
  private val both = setOf(Side.white, Side.black)
  private fun cell(name: String): Cell = game.board.cell(named = name)!!
  private fun move(from: String, to: String) = Move(from = cell(from), to = cell(to))

  /// As a `BoardInteraction()` just made: the Swift compares the two values.
  private fun assertFresh(touch: BoardInteraction, message: String = "") {
    assertNull(message, touch.selected)
    assertTrue(message, touch.legalMoves.isEmpty())
    assertFalse(message, touch.isHolding)
  }

  @Test fun dragging() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    assertTrue(touch.isHolding)
    assertEquals(listOf(cell("f6")), touch.targets)
    assertEquals(BoardInteraction.Release.move(move("f5", "f6")), touch.release(cell("f6")))
    assertFresh(touch)
  }

  @Test fun tappingAPieceAndThenATile() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    assertEquals(BoardInteraction.Release.nothing, touch.release(cell("f5")))
    assertEquals(cell("f5"), touch.selected)
    touch.press(cell("f6"), game = game, movable = both)
    assertFalse("the piece stays put until the tap ends", touch.isHolding)
    assertEquals(BoardInteraction.Release.move(move("f5", "f6")), touch.release(cell("f6")))
  }

  @Test fun tappingASelectedPiecePutsItDown() {
    val touch = BoardInteraction()
    repeat(2) {
      touch.press(cell("f5"), game = game, movable = both)
      touch.release(cell("f5"))
    }
    assertNull(touch.selected)
  }

  @Test fun aSelectedPieceCanStillBeDragged() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    touch.release(cell("f5"))
    touch.press(cell("f5"), game = game, movable = both)
    assertTrue(touch.isHolding)
    assertEquals(BoardInteraction.Release.move(move("f5", "f6")), touch.release(cell("f6")))
  }

  @Test fun tappingAnotherOfYourPiecesPicksThatUpInstead() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    touch.release(cell("f5"))
    touch.press(cell("g4"), game = game, movable = both)
    assertEquals(BoardInteraction.Release.nothing, touch.release(cell("g4")))
    assertEquals(cell("g4"), touch.selected)
  }

  @Test fun anIllegalTileIsRefused() {
    for (name in listOf("f7", "e4", null)) {
      val touch = BoardInteraction()
      touch.press(cell("f5"), game = game, movable = both)
      assertEquals(BoardInteraction.Release.refused, touch.release(name?.let { cell(it) }))
      assertNull(touch.selected)
    }
  }

  @Test fun pressingOutsideTheBoardPutsThePieceDownQuietly() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    touch.release(cell("f5"))
    touch.press(null, game = game, movable = both)
    assertEquals(BoardInteraction.Release.nothing, touch.release(null))
    assertNull(touch.selected)
  }

  @Test fun onlyTheSideToMoveAndOnlyMovableSides() {
    for ((name, movable) in listOf("f7" to both, "f5" to setOf(Side.black), "f5" to emptySet(), "f6" to both)) {
      val touch = BoardInteraction()
      touch.press(cell(name), game = game, movable = movable)
      assertFresh(touch, name)
      assertEquals(BoardInteraction.Release.nothing, touch.release(cell("f6")))
    }
  }

  @Test fun nothingMovesAfterTheGame() {
    val game = (1L..40L).firstNotNullOfOrNull { seed -> randomGame(seed = seed, plies = 2000).last().takeIf { it.outcome != null } }
    assertNotNull(game)
    for (cell in game!!.board.allCells) {
      val touch = BoardInteraction()
      touch.press(cell, game = game, movable = both)
      assertNull(touch.selected)
    }
  }

  @Test fun promotionOffersEachPieceAndLightsItsTileOnce() {
    val game = Game(Variant.glinski, from = Position(Variant.glinski, white = "Kg1 Pf10", black = "Kb4"))
    val touch = BoardInteraction()
    touch.press(cell("f10"), game = game, movable = both)
    assertEquals(listOf(cell("f11")), touch.targets)
    val release = touch.release(cell("f11"))
    assertTrue("expected a choice", release is BoardInteraction.Release.promotion)
    assertEquals(
      listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight),
      (release as BoardInteraction.Release.promotion).moves.map { it.promotion },
    )
  }

  /// The tiles a pawn would be promoted on, which have a star rather than a dot (`BoardTargets`):
  /// taking on the end of a file promotes too, though a tile whose piece would be taken has its
  /// piece's glow.
  @Test fun aPawnsPromotionTilesAreKnown() {
    val game = Game(Variant.glinski, from = Position(Variant.glinski, white = "Kg1 Pf10", black = "Kb4 Ng10"))
    val touch = BoardInteraction()
    touch.press(cell("f10"), game = game, movable = both)
    assertEquals(setOf(cell("f11"), cell("g10")), touch.promotions)
    touch.press(cell("g1"), game = game, movable = both)
    assertTrue("a king is never promoted", touch.promotions.isEmpty())
  }

  @Test fun aTouchTakenAwayPutsThePieceBack() {
    val touch = BoardInteraction()
    touch.press(cell("f5"), game = game, movable = both)
    touch.cancel()
    assertFresh(touch)
  }
}
