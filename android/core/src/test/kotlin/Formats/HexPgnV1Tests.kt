package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class HexPgnV1Tests {
  /// The test's own plain reader and the real one agree, and writing gives 1.x's bytes back.
  @Test fun everyRecordedGameSurvivesByteForByte() {
    for (v1 in FormatsFixtures.v1Games) {
      val moves = HexPgnV1.moves(from = v1.hexPgn)
      assertEquals(v1.moves, moves)
      assertEquals(v1.hexPgn, HexPgnV1.bytes(`for` = moves))
      assertEquals(v1.hexPgn, OnlineMoves.field(`for` = moves))
      assertEquals(moves, OnlineMoves.moves(from = v1.hexPgn))
    }
  }

  @Test fun everyPromotionOfEitherSideIsReadBack() {
    val glinski = Variant.glinski
    val board = glinski.board
    for (side in Side.entries) {
      val ends = board.allCells.filter { cell ->
        val step = if (side == Side.white) HexVector.up else HexVector.down
        board.cell(at = board.coordinate(of = cell) + step) == null
      }
      assertEquals(11, ends.size)
      for (to in ends) {
        for (kind in glinski.promotion.choices) {
          val opening = if (side == Side.white) emptyList() else listOf(Move(from = Cell(index = 6), to = Cell(index = 7)))
          val moves = opening + listOf(Move(from = Cell(index = 45), to = to, promotion = kind))
          assertEquals(moves, HexPgnV1.moves(from = HexPgnV1.bytes(`for` = moves)))
        }
      }
    }
  }

  /// The server sends a move as its two numbers, and the ply says whose it is.
  @Test fun aMoveIsItsTwoNumbers() {
    for (v1 in FormatsFixtures.v1Games.take(20)) {
      v1.moves.forEachIndexed { ply, move ->
        val pair = OnlineMoves.pair(`for` = move)
        assertEquals(v1.hexPgn.subList(1 + 2 * ply, 3 + 2 * ply), pair)
        assertEquals(move, OnlineMoves.move(from = pair, ply = ply))
      }
    }
    assertThrows(FormatError::class.java) { OnlineMoves.move(from = listOf(6), ply = 0) }
    assertThrows(FormatError::class.java) { OnlineMoves.move(from = listOf(6, 8), ply = -1) }
    assertThrows(FormatError::class.java) { OnlineMoves.move(from = listOf(6, 256), ply = 0) }
    assertThrows(FormatError::class.java) { OnlineMoves.move(from = listOf(-1, 8), ply = 0) }
  }

  @Test fun noMovesAndHalfMoves() {
    assertEquals(emptyList<Move>(), HexPgnV1.moves(from = emptyList()))
    assertEquals(emptyList<Move>(), HexPgnV1.moves(from = listOf(0)))
    assertEquals(emptyList<Move>(), HexPgnV1.moves(from = listOf(0, 6)))
    assertEquals(listOf(0), HexPgnV1.bytes(`for` = emptyList()))
  }

  @Test fun badDataIsRefusedNotCrashedOn() {
    assertEquals(
      FormatError.unknownVariant("11"), assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(11, 6, 8)) })
    assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(0, 200, 8)) }
    assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(0, 6, 255)) }
    assertThrows(FormatError::class.java) { OnlineMoves.moves(from = listOf(0, 6, -1)) }
    assertThrows(FormatError::class.java) { OnlineMoves.moves(from = listOf(0, 6, 256)) }
    // ANDROID: the Swift's bytes cannot be these; a list of whole numbers can.
    assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(0, 6, -1)) }
    assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(0, -6, 8)) }
    assertThrows(FormatError::class.java) { HexPgnV1.moves(from = listOf(0, 6, 256)) }
  }

  @Test fun noRandomBytesCrash() {
    val random = SeededGenerator(seed = 1uL)
    for (turn in 0 until 5_000) {
      val bytes = listOf(0) + (0 until 20).map { Int.random(`in` = 0..255, using = random) }
      val moves = try {
        HexPgnV1.moves(from = bytes)
      } catch (_: FormatError) {
        continue
      }
      try {
        Game(Variant.glinski, trusting = moves)
      } catch (_: Game.IllegalMove) {
      }
    }
  }
}
