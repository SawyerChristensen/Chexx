package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// What McCooey's game does differently from Gliński's, on the same board with the same pieces.
class McCooeyTests {
  private val mccooey = Variant.mccooey

  private fun game(white: String, black: String, toMove: Side = Side.white): Game =
    Game(mccooey, from = Position(mccooey, white = white, black = black, sideToMove = toMove))

  @Test fun startsWithSevenPawnsASide() {
    val start = Position(mccooey)
    for (side in Side.entries) {
      val pawns = start.pieces(of = side).filter { it.piece.kind == PieceKind.ID.pawn }
      assertEquals(7, pawns.size)
      assertEquals(16, start.pieces(of = side).size)
    }
    assertEquals(mccooey.board.cell(named = "g1"), start.royalCell(of = Side.white))
    assertEquals(mccooey.board.cell(named = "g10"), start.royalCell(of = Side.black))
    assertEquals(Piece(Side.black, PieceKind.ID.pawn), start[mccooey.board.cell(named = "f8")!!])
    assertEquals(Piece(Side.black, PieceKind.ID.knight), start[mccooey.board.cell(named = "e9")!!])
  }

  @Test fun theCentrePawnCannotPushTwo() {
    val start = Position(mccooey)
    assertEquals(listOf("f5"), start.destinations(mccooey, from = "f4"))
    assertEquals(listOf("e4", "e5"), start.destinations(mccooey, from = "e3"))
    assertEquals(listOf("c2", "c3"), start.destinations(mccooey, from = "c1"))

    val black = Position(mccooey, white = "Kg1", black = "Kg10 Pf8 Pe8", sideToMove = Side.black)
    assertEquals(listOf("f7"), black.destinations(mccooey, from = "f8"))
    assertEquals(listOf("e6", "e7"), black.destinations(mccooey, from = "e8"))
  }

  /// Along either forward diagonal, as a bishop moves, and never onto the tiles beside it that a
  /// Gliński pawn takes on.
  @Test fun pawnsCaptureLikeBishops() {
    val position = Position(mccooey, white = "Kg1 Pe5", black = "Kg10 Nd6 Nf7 Nd5 Nf6")
    assertEquals(listOf("d6", "e6", "f7"), position.destinations(mccooey, from = "e5"))
  }

  /// Wikipedia's example: a pawn on d5 takes one that has just gone from e8 to e6.
  @Test fun capturesEnPassantAsWikipediaShows() {
    val game = game(white = "Kg1 Pd5", black = "Kg10 Pe8", toMove = Side.black).playing("e8 e6")
    assertEquals(listOf("d6", "e7"), game.position.destinations(mccooey, from = "d5"))

    val record = game.playing("d5 e7").lastMove!!
    assertTrue(record.isEnPassant)
    assertEquals(mccooey.board.cell(named = "e6"), record.capturedOn)
    assertEquals("dxe7", record.notation)
  }

  @Test fun promotesAtTheEndOfItsFile() {
    val position = Position(mccooey, white = "Kg1 Pg9", black = "Ka6")
    val moves = position.legalMoves(from = mccooey.board.cell(named = "g9")!!)
    assertEquals(
      listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight),
      moves.map { it.promotion })
  }

  /// In Gliński's game the side that stalemates wins three quarters.
  @Test fun stalemateIsADraw() {
    val stalemate = Outcome.stalemate(by = Side.white)
    assertEquals(0.5, mccooey.score(of = Side.white, `for` = stalemate), 0.0)
    assertNull(mccooey.winner(of = stalemate))
    assertEquals(Side.white, Variant.glinski.winner(of = stalemate))
    assertEquals(Side.black, mccooey.winner(of = Outcome.checkmate(winner = Side.black)))
  }
}
