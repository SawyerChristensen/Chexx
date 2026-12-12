package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class PawnTests {
  private val glinski = Variant.glinski

  private fun game(white: String, black: String, toMove: Side = Side.white): Game =
    Game(glinski, from = Position(glinski, white = white, black = black, sideToMove = toMove))

  private fun refused(play: () -> Unit) {
    assertThrows(Game.IllegalMove::class.java) { play() }
  }

  // MARK: - Pushes

  @Test fun pushesOneOrTwoFromItsStart() {
    assertEquals(listOf("e5", "e6"), Position(glinski).destinations(glinski, from = "e4"))
    assertEquals(listOf("f6"), Position(glinski).destinations(glinski, from = "f5"))
  }

  @Test fun cannotJumpOnAPush() {
    val position = Position(glinski, white = "Ka1 Pe4", black = "Kl6 Ne5")
    assertEquals(emptyList<String>(), position.destinations(glinski, from = "e4"))
  }

  /// Official rules. 1.x did not allow this.
  @Test fun pushesTwoAfterCapturingOntoAnotherPawnsStart() {
    val game = game(white = "Ka1 Pe4", black = "Kl6 Nf5").playing("e4 f5", "l6 l5")
    assertEquals(listOf("f6", "f7"), game.position.destinations(glinski, from = "f5"))
  }

  // MARK: - En passant

  @Test fun capturesEnPassant() {
    val game = game(white = "Ka1 Pf5", black = "Kl6 Pg6").playing("f5 f7")
    assertEquals(listOf("f6", "g5"), game.position.destinations(glinski, from = "g6"))

    val record = game.playing("g6 f6").lastMove!!
    assertTrue(record.isEnPassant)
    assertEquals(Piece(Side.white, PieceKind.ID.pawn), record.captured)
    assertEquals(glinski.board.cell(named = "f7"), record.capturedOn)
    assertEquals("gxf6", record.notation)
  }

  @Test fun enPassantLastsOneTurn() {
    val game = game(white = "Ka1 Pf5", black = "Kl6 Pg6").playing("f5 f7", "l6 l5", "a1 a2")
    assertEquals(listOf("g5"), game.position.destinations(glinski, from = "g6"))
  }

  /// In 1.x, answering a double push with another kept the first pawn capturable for ever.
  @Test fun enPassantExpiresAfterTwoDoublePushes() {
    val game = game(white = "Ka1 Pf5", black = "Kl6 Pg6 Pb7").playing("f5 f7", "b7 b5", "a1 a2")
    assertEquals(listOf("g5"), game.position.destinations(glinski, from = "g6"))
  }

  @Test fun aSinglePushCannotBeTakenEnPassant() {
    val game = game(white = "Ka1 Pf6", black = "Kl6 Pg6").playing("f6 f7")
    assertEquals(listOf("g5"), game.position.destinations(glinski, from = "g6"))
  }

  @Test fun onlyPawnsCaptureEnPassant() {
    val game = game(white = "Ka1 Pf5", black = "Kl6 Rg5").playing("f5 f7", "g5 f6")
    assertNull(game.lastMove?.captured)
  }

  /// Both pawns leave the rook's line at once, which uncovers a check on i4.
  @Test fun cannotCaptureEnPassantIntoCheck() {
    val free = game(white = "Ka1 Pf5", black = "Ki4 Pg6").playing("f5 f7")
    assertEquals(listOf("f6", "g5"), free.position.destinations(glinski, from = "g6"))
    val pinned = game(white = "Ka1 Rd7 Pf5", black = "Ki4 Pg6").playing("f5 f7")
    assertEquals(listOf("g5"), pinned.position.destinations(glinski, from = "g6"))
  }

  // MARK: - Promotion

  @Test fun promotesAtTheEndOfItsFile() {
    val position = Position(glinski, white = "Ka1 Pg9", black = "Ka6")
    val moves = position.legalMoves(from = glinski.board.cell(named = "g9")!!)
    assertEquals(
      listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight),
      moves.map { it.promotion })

    val game = Game(glinski, from = position).playing("g9 g10 rook")
    assertEquals(Piece(Side.white, PieceKind.ID.rook), game.position[glinski.board.cell(named = "g10")!!])
    assertEquals(PieceKind.ID.pawn, game.lastMove?.piece?.kind)
    assertEquals("g10=R", game.lastMove?.notation)
    assertEquals(1, game.tally.promotions(by = Side.white))
    assertEquals(0, game.tally.promotions(by = Side.black))
  }

  @Test fun aPromotionMustNameAPiece() {
    val game = game(white = "Ka1 Pg9", black = "Ka6")
    refused { game.playing("g9 g10") }
    refused { game.playing("g9 g10 king") }
    refused { game.playing("a1 a2 queen") }
  }

  @Test fun blackPromotesAtTheBottom() {
    val game = game(white = "Kl6", black = "Ka6 Pd2", toMove = Side.black).playing("d2 d1 queen")
    assertEquals(Piece(Side.black, PieceKind.ID.queen), game.position[glinski.board.cell(named = "d1")!!])
  }

  // MARK: - The board's edge

  /// 1.x looked for a pawn to take en passant on the tile before or after the one a pawn landed
  /// on, and crashed when a pawn took a piece on the first or last tile of an edge file (the
  /// Organizer's most common crash, 1.1 to 1.3.3). Played here, and on trust, as a move from
  /// a 1.x opponent comes.
  @Test fun capturesOntoTheEndsOfTheEdgeFiles() {
    val white = game(white = "Kf1 Pb1 Pk1", black = "Kf11 Na1 Nl1")
    val black = game(white = "Kf1 Na6 Nl6", black = "Kf11 Pb7 Pk7", toMove = Side.black)
    val captures = listOf(white to "b1 a1", white to "k1 l1", black to "b7 a6", black to "k7 l6")
    for ((start, text) in captures) {
      val move = glinski.move(text)
      val side = start.position.sideToMove
      for (game in listOf(start.playing(text), start.playing(trusting = move).game)) {
        assertEquals(text, Piece(side, PieceKind.ID.pawn), game.position[move.to])
        assertEquals(text, Piece(side.opponent, PieceKind.ID.knight), game.lastMove?.captured)
        assertEquals(text, false, game.lastMove?.isEnPassant)
      }
    }
  }
}

/// Saved 1.x games may contain moves these rules would refuse.
class TrustedReplayTests {
  private val glinski = Variant.glinski
  private val lateCapture: List<Move>
    get() = listOf("b1 b2", "f7 f6", "e4 e6", "b7 b5", "c2 c3", "f6 e5").map { glinski.move(it) }

  private fun refused(play: () -> Unit) {
    assertThrows(Game.IllegalMove::class.java) { play() }
  }

  @Test fun aLateEnPassantCaptureIsReplayedAs1xPlayedIt() {
    Game(glinski, replaying = lateCapture.dropLast(1))
    refused { Game(glinski, replaying = lateCapture) }
    val game = Game(glinski, trusting = lateCapture)
    assertEquals(glinski.board.cell(named = "e6"), game.lastMove?.capturedOn)
    assertNull(game.position[glinski.board.cell(named = "e6")!!])
    assertEquals(game.position.hashFromScratch, game.position.hash)
  }

  @Test fun movesFromNowhereAreRefused() {
    refused { Game(glinski, trusting = listOf(glinski.move("f6 f7"))) }
    refused { Game(glinski, trusting = listOf(glinski.move("b7 b6"))) }
    refused { Game(glinski).playing(trusting = glinski.move("b7 b6")) }
  }

  /// How an online game takes a move from a player on 1.x.
  @Test fun oneTrustedMoveIsPlayedAsAWholeTrustedGameIs() {
    val before = Game(glinski, replaying = lateCapture.dropLast(1))
    val (after, events) = before.playing(trusting = lateCapture.last())
    val whole = Game(glinski, trusting = lateCapture)
    assertEquals(whole.records, after.records)
    assertEquals(whole.position, after.position)
    assertEquals(GameEvent.moved(whole.lastMove!!), events.first())
  }

  @Test fun aLegalMovePlayedOnTrustGivesTheSameEvents() {
    val start = Game(glinski, replaying = lateCapture.dropLast(1))
    val move = glinski.move("b5 b4")
    val trusted = start.playing(trusting = move)
    val checked = start.playing(move)
    assertEquals(checked.events, trusted.events)
    assertEquals(checked.game.position, trusted.game.position)
  }
}
