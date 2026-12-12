package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PlacedPieceTests {
  @Test fun startsWhereThePiecesStart() {
    val placed = Game(Variant.glinski).placedPieces
    assertEquals(36, placed.size)
    assertTrue(placed.all { it.id == it.cell })
  }

  /// Through a few hundred random moves with captures, en passant and promotion, every piece keeps
  /// its identity and is where the rules say.
  @Test fun followsEveryPiece() {
    for (seed in 1L..20L) {
      val expected = Game(Variant.glinski).position.pieces.associate { it.cell to it.cell }.toMutableMap()
      for (game in randomGame(seed = seed, plies = 200).drop(1)) {
        val record = game.lastMove!!
        record.capturedOn?.let { expected.remove(it) }
        expected[record.move.to] = expected.remove(record.move.from)!!
        val placed = game.placedPieces
        assertEquals(expected.size, placed.size)
        for (piece in placed) {
          assertEquals(piece.id, expected[piece.cell])
          assertEquals(piece.piece, game.position[piece.cell])
        }
      }
    }
  }

  @Test fun orderDoesNotChange() {
    var earlier = Game(Variant.glinski).placedPieces.map { it.id }
    for (game in randomGame(seed = 5, plies = 100)) {
      val ids = game.placedPieces.map { it.id }
      assertEquals(earlier.filter { ids.toSet().contains(it) }, ids)
      earlier = ids
    }
  }

  @Test fun aPawnKeepsItsIdentityWhenPromoted() {
    val start = Game(Variant.glinski, from = Position(Variant.glinski, white = "Kg1 Pf10", black = "Kb4"))
    val f10 = start.board.cell(named = "f10")!!
    val f11 = start.board.cell(named = "f11")!!
    val game = start.playing(Move(from = f10, to = f11, promotion = PieceKind.ID.queen)).game
    val queen = game.placedPieces.first { it.cell == f11 }
    assertEquals(f10, queen.id)
    assertEquals(Piece(Side.white, PieceKind.ID.queen), queen.piece)
  }
}
