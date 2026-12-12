package com.owlorchard.hexchess

import kotlinx.coroutines.delay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/// Giving an online game up, and agreeing a draw, between two devices on the in-memory server,
/// which settles both as the Hex Chess server does (`Backend/cloudflare/src/games/match.ts`): the
/// game ends for both players when the server says so, and not before. And looking back through
/// one, which changes nothing in it.
///
/// ANDROID: what the Swift's tests say of the Lock Screen's Live Activity is left out, there being
/// none.
class OnlineEndingTests {
  /// Two devices at one game: Ana made it and plays Black, Sam joined it and plays White.
  private class Table(
    val server: InMemoryServer,
    val maker: OnlineDevice,
    val joiner: OnlineDevice,
    val made: OnlineMatch,
    val joined: OnlineMatch,
    val black: GameController,
    val white: GameController,
  ) {
    val code: String get() = made.code
    val game: OnlineGame? get() = server.games[made.code]
  }

  private suspend fun table(makerElo: Int = Elo.start, guestJoins: Boolean = false): Table {
    val server = InMemoryServer()
    server.putPlayer("maker", name = "Ana", elo = makerElo)
    server.putPlayer("joiner", name = "Sam", elo = if (guestJoins) null else Elo.start)
    val maker = OnlineDevice("maker", on = server)
    val joiner = OnlineDevice("joiner", on = server, isGuest = guestJoins)
    val made = maker.lobby.create()
    val black = maker.play(made)
    val joined = joiner.lobby.join(made.code)
    val white = joiner.play(joined)
    waitFor("the maker to see someone join") { made.isBeingPlayed && made.opponent != null }
    return Table(server = server, maker = maker, joiner = joiner, made = made, joined = joined, black = black, white = white)
  }

  /// Plays `moves` on the two boards, each waiting for the other to see it.
  private suspend fun play(moves: List<Move>, at: Table) {
    val table = at
    for (move in moves) {
      val ply = table.white.game.moves.size
      val (mover, other) = if (ply % 2 == 0) Pair(table.white, table.black) else Pair(table.black, table.white)
      mover.play(move)
      assertEquals(ply + 1, mover.game.moves.size)
      waitFor("move ${ply + 1} to reach the other device") { other.game.moves.size == ply + 1 }
    }
  }

  private val opening: List<Move> get() = TestGames.whiteMatesInNine.take(3)

  // MARK: - Looking back

  /// Stepping back through an online game only looks, as on chess.com: the board takes no move
  /// until it is back at the newest, nothing reaches the server, and the opponent's next move
  /// brings the board back to the game as it stands.
  @Test
  fun testLookingBackOnlineTakesNoMoveAndTheNextMoveBringsTheBoardBack() = onMain {
    val table = table()
    play(opening, at = table)
    val reply = TestGames.whiteMatesInNine[3]
    assertEquals(setOf(Side.black), table.black.movableSides)

    table.black.step(by = -1)
    assertEquals(2, table.black.shownPly)
    assertEquals("an earlier move is only looked at", emptySet<Side>(), table.black.movableSides)
    table.black.play(reply)
    assertEquals("a move that is legal as the game stands is still refused", opening, table.black.game.moves)
    assertEquals(2, table.black.shownPly)
    assertEquals("and the server never hears of it", opening, table.game?.moves)

    // White looks back too, while waiting. Black's move, made at the newest, arrives.
    table.white.show(ply = 0)
    assertEquals(emptySet<Side>(), table.white.movableSides)
    table.black.show(ply = 99)
    assertEquals(setOf(Side.black), table.black.movableSides)
    table.black.play(reply)
    waitFor("Black's move to reach White") { table.white.game.moves.size == 4 }
    assertEquals("the board shows the game as it stands", 4, table.white.shownPly)
    assertEquals(setOf(Side.white), table.white.movableSides)
  }

  // MARK: - Resigning

  @Test
  fun testResigningEndsTheGameForBothAndTheServerRatesItALoss() = onMain {
    val table = table()
    play(opening, at = table)
    assertEquals(listOf(GameAction.resign, GameAction.offerDraw), table.black.mode.actions)
    assertTrue(table.black.canResign)

    table.black.resign()

    assertNull("not over until the server says so", table.black.game.outcome)
    assertFalse("once is enough", table.black.canResign)
    waitFor("both boards to end") { table.black.game.outcome != null && table.white.game.outcome != null }
    assertEquals(Outcome.resignation(winner = Side.white), table.black.game.outcome)
    assertEquals(Outcome.resignation(winner = Side.white), table.white.game.outcome)
    assertEquals("the board is as it was left", opening, table.white.game.moves)
    assertEquals(OnlineGame.End(kind = "resignation", winner = Side.white, ply = 3), table.game?.end)
    assertEquals(true, table.game?.rated)

    waitFor("both ratings") {
      table.joined.rating != OnlineMatch.RatingChange.unknown && table.made.rating != OnlineMatch.RatingChange.unknown
    }
    assertEquals(OnlineMatch.RatingChange.changed(from = 1000, to = 1016), table.joined.rating)
    assertEquals(OnlineMatch.RatingChange.changed(from = 1000, to = 984), table.made.rating)
    assertEquals(1016, table.server.players["joiner"]?.elo)
    assertEquals(984, table.server.players["maker"]?.elo)

    // The server said it; neither app reports it back, so nothing is there to dispute.
    assertNull(table.server.reports[table.code])
    assertNull(table.maker.lastGame.code)
    assertNull(table.joiner.lastGame.code)
    assertEquals(emptySet<Side>(), table.white.movableSides)
    assertFalse(table.white.canResign || table.white.canOfferDraw)
  }

  /// Whoever is to move may resign, and a game against a guest still counts for neither.
  @Test
  fun testEitherPlayerMayResignOnEitherTurn() = onMain {
    val table = table(guestJoins = true)
    assertEquals(Side.white, table.white.game.sideToMove)

    table.white.resign()

    waitFor("both boards to end") { table.black.game.outcome != null && table.white.game.outcome != null }
    assertEquals(Outcome.resignation(winner = Side.black), table.black.game.outcome)
    assertEquals(OnlineGame.End(kind = "resignation", winner = Side.black, ply = 0), table.game?.end)
    assertEquals(false, table.game?.rated)
    waitFor("the guest to be told") { table.joined.rating == OnlineMatch.RatingChange.guest }
    assertEquals(Elo.start, table.server.players["maker"]?.elo)
  }

  @Test
  fun testAGameNobodyHasJoinedCannotBeResigned() = onMain {
    val server = InMemoryServer()
    val maker = OnlineDevice("maker", on = server)
    val made = maker.lobby.create()
    val black = maker.play(made)

    assertFalse(black.canResign)
    assertFalse(black.canOfferDraw)
    black.resign()
    made.resign()
    delay(30)

    assertEquals(OnlineGame.Status.waiting, server.games[made.code]?.status)
    assertNull(black.game.outcome)
    assertEquals(InMemoryServer.Refused.reason("notPlaying"), refusal { server.resign(made.code, by = "maker") })
  }

  /// The winner's device was away: the game it comes back to is over, and says so once.
  @Test
  fun testAGameResignedWhileItsOpponentWasAwayEndsWhenTheyComeBackAndOnlyThen() = onMain {
    val table = table()
    play(opening, at = table)
    table.white.stop()
    assertEquals("left in the middle, to come back to", table.code, table.joiner.lastGame.code)

    table.server.resign(table.code, by = "maker")
    val back = table.joiner.lobby.resume()
    assertNull("this device has not shown the end yet", back.startingEnd)
    val white = table.joiner.play(back)

    assertNull(white.game.outcome)
    waitFor("the game to end on coming back") { white.game.outcome != null }
    assertEquals(Outcome.resignation(winner = Side.white), white.game.outcome)
    assertNull(table.joiner.lastGame.code)

    // Its code typed in again shows the finished game, and tells nobody anything twice.
    val again = table.joiner.lobby.join(table.code)
    assertEquals(Outcome.resignation(winner = Side.white), again.startingEnd)
    val shown = table.joiner.play(again)
    assertEquals("over from the start", Outcome.resignation(winner = Side.white), shown.game.outcome)
  }

  // MARK: - Agreeing a draw

  @Test
  fun testADrawOfferedAndAcceptedEndsTheGameAHalfEach() = onMain {
    val table = table(makerElo = 1200)
    play(opening, at = table)
    assertTrue(table.white.canOfferDraw)

    table.white.offerDraw()

    assertEquals("shown at once on the device that offered", DrawOffer.ours, table.white.drawOffer)
    assertFalse(table.white.canOfferDraw)
    waitFor("the offer to reach the other device") { table.black.drawOffer == DrawOffer.theirs }
    assertEquals(Side.white, table.game?.drawOffer)
    assertFalse("there is one to answer", table.black.canOfferDraw)
    assertNull(table.black.game.outcome)

    table.black.answerDraw(accepting = true)

    waitFor("both boards to end") { table.black.game.outcome != null && table.white.game.outcome != null }
    assertEquals(Outcome.agreement, table.black.game.outcome)
    assertEquals(Outcome.agreement, table.white.game.outcome)
    assertNull(table.white.drawOffer)
    assertEquals(OnlineGame.End(kind = "agreement", winner = null, ply = 3), table.game?.end)
    assertNull(table.game?.drawOffer)

    // The better-rated player loses a little by drawing.
    val makerAfter = Elo.rating(1200, against = 1000, scoring = 0.5)
    val joinerAfter = Elo.rating(1000, against = 1200, scoring = 0.5)
    assertTrue(makerAfter < 1200)
    waitFor("both ratings") {
      table.joined.rating != OnlineMatch.RatingChange.unknown && table.made.rating != OnlineMatch.RatingChange.unknown
    }
    assertEquals(OnlineMatch.RatingChange.changed(from = 1200, to = makerAfter), table.made.rating)
    assertEquals(OnlineMatch.RatingChange.changed(from = 1000, to = joinerAfter), table.joined.rating)
    assertNull(table.server.reports[table.code])
  }

  @Test
  fun testADrawDeclinedLeavesTheGameGoingAndTheNextOfferWaitsTwoMoves() = onMain {
    val table = table()

    table.white.offerDraw()
    waitFor("the offer to reach the other device") { table.black.drawOffer == DrawOffer.theirs }
    table.black.answerDraw(accepting = false)

    assertNull("put away at once on the device that answered", table.black.drawOffer)
    waitFor("the offerer to hear") { table.white.drawOffer == null }
    assertNull(table.game?.drawOffer)
    assertEquals(OnlineGame.Status.playing, table.game?.status)
    assertNull(table.white.game.outcome)
    assertFalse("not again so soon", table.white.canOfferDraw)
    assertTrue("the other player may", table.black.canOfferDraw)

    play(opening.take(2), at = table)

    waitFor("the wait to be over") { table.white.canOfferDraw }
    table.white.offerDraw()
    waitFor("the second offer to arrive") { table.black.drawOffer == DrawOffer.theirs }
  }

  /// Moving on is how a player says no without saying it; the offerer's own move leaves it.
  @Test
  fun testTheOpponentsMoveTurnsADrawOfferDown() = onMain {
    val table = table()

    table.white.offerDraw()
    waitFor("the offer to arrive") { table.black.drawOffer == DrawOffer.theirs }
    play(opening.take(1), at = table)
    delay(30)
    assertEquals("White's own move leaves the offer standing", DrawOffer.theirs, table.black.drawOffer)

    play(listOf(opening[1]), at = table)

    waitFor("the offer to go") { table.white.drawOffer == null && table.black.drawOffer == null }
    assertNull(table.game?.drawOffer)
    assertNull(table.white.game.outcome)
  }

  /// Two offers that cross are an agreement.
  @Test
  fun testOfferingWhileTheOthersOfferStandsAcceptsIt() = onMain {
    val table = table()

    table.white.offerDraw()
    waitFor("the offer to reach the server") { table.game?.drawOffer == Side.white }
    table.server.draw(DrawAction.offer, table.code, by = "maker")

    waitFor("both boards to end") { table.black.game.outcome != null && table.white.game.outcome != null }
    assertEquals(Outcome.agreement, table.white.game.outcome)
    assertEquals("agreement", table.game?.end?.kind)
  }

  /// The server keeps the wait between offers, whatever a device remembers: an offer it turns
  /// down is taken back off the screen.
  @Test
  fun testAnOfferTheServerTurnsDownIsTakenBack() = onMain {
    val table = table()
    table.white.offerDraw()
    waitFor("the offer to arrive") { table.black.drawOffer == DrawOffer.theirs }
    table.black.answerDraw(accepting = false)
    waitFor("the offerer to hear") { table.white.drawOffer == null }

    // The app was closed and opened again, and has forgotten when it last offered.
    table.white.stop()
    val back = table.joiner.lobby.resume()
    val white = table.joiner.play(back)
    assertTrue(white.canOfferDraw)
    white.offerDraw()
    assertEquals(DrawOffer.ours, white.drawOffer)

    waitFor("the offer to be taken back") { white.drawOffer == null }
    assertNull(table.game?.drawOffer)
    assertNull(table.black.drawOffer)
  }

  // MARK: - The server's rules, asked directly

  @Test
  fun testTheServerRefusesWhatTheRealOneRefuses() = onMain {
    val table = table()
    val server = table.server

    assertEquals(InMemoryServer.Refused.reason("noOffer"), refusal { server.draw(DrawAction.accept, table.code, by = "maker") })
    assertEquals(InMemoryServer.Refused.reason("notYourGame"), refusal { server.draw(DrawAction.offer, table.code, by = "stranger") })
    assertEquals(InMemoryServer.Refused.reason("notYourGame"), refusal { server.resign(table.code, by = "stranger") })
    assertEquals(InMemoryServer.Refused.notFound, refusal { server.resign("NOSUCH", by = "maker") })
    assertNull("nothing to decline is no harm", refusal { server.draw(DrawAction.decline, table.code, by = "maker") })

    server.draw(DrawAction.offer, table.code, by = "maker")
    assertNull("a retry is harmless", refusal { server.draw(DrawAction.offer, table.code, by = "maker") })
    assertEquals(
      "nobody accepts their own offer",
      InMemoryServer.Refused.reason("noOffer"), refusal { server.draw(DrawAction.accept, table.code, by = "maker") },
    )
    server.draw(DrawAction.decline, table.code, by = "joiner")
    assertEquals(InMemoryServer.Refused.reason("tooSoon"), refusal { server.draw(DrawAction.offer, table.code, by = "maker") })

    server.resign(table.code, by = "joiner")
    assertNull("a retry is harmless", refusal { server.resign(table.code, by = "joiner") })
    assertEquals(InMemoryServer.Refused.reason("notPlaying"), refusal { server.resign(table.code, by = "maker") })
    assertEquals(InMemoryServer.Refused.reason("notPlaying"), refusal { server.draw(DrawAction.offer, table.code, by = "maker") })
    assertEquals(Side.black, server.games[table.code]?.end?.winner)
  }

  /// An app that has not heard of the resignation may still send a move, or an end it saw:
  /// neither is a dispute, and the ratings stand.
  @Test
  fun testAMoveOrAReportAfterAResignationDisputesNothing() = onMain {
    val table = table()
    table.server.resign(table.code, by = "maker")
    assertEquals(true, table.game?.rated)

    assertThrows(Exception::class.java) { table.server.play(opening[0], ply = 0, table.code, by = "joiner") }
    table.server.report(Outcome.resignation(winner = Side.white), ply = 0, table.code, by = "joiner")
    table.server.report(Outcome.checkmate(winner = Side.black), ply = 0, table.code, by = "maker")

    assertEquals(true, table.game?.rated)
    assertEquals("resignation", table.game?.end?.kind)
    assertEquals(1016, table.server.players["joiner"]?.elo)
  }

  /// What the server said no with, or nil if it did not.
  private fun refusal(body: () -> Unit): InMemoryServer.Refused? =
    try {
      body()
      null
    } catch (refused: InMemoryServer.Refused) {
      refused
    }
}
