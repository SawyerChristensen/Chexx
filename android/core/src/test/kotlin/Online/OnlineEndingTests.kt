package com.owlorchard.hexchess

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/// Giving an online game up, and agreeing a draw, between two devices on the in-memory server,
/// which settles both as the Hex Chess server does (`Backend/cloudflare/src/games/match.ts`): the
/// game ends for both players when the server says so. And the players the server knows.
@OptIn(ExperimentalCoroutinesApi::class)
class OnlineEndingTests {
  private val moves get() = OnlineTestGames.blackMatesInEight

  // MARK: - Resigning, and agreeing a draw

  @Test
  fun testResigningEndsTheGameForBothAndTheServerRatesItALoss() = runTest {
    val table = serverTable()
    val opening = moves.take(3)
    play(opening, at = table)

    table.maker.session.resign(table.code)
    runCurrent()

    for (device in listOf(table.maker, table.joiner)) {
      assertEquals(OnlineGame.End(kind = "resignation", winner = Side.white, ply = 3), device.game?.end)
      assertEquals(Outcome.resignation(winner = Side.white), device.game?.end?.madeByPlayers)
      assertEquals("the board is as it was left", opening, device.game?.moves)
    }
    assertEquals(true, table.game?.rated)
    assertEquals(1016, table.server.players["joiner"]?.elo)
    assertEquals(984, table.server.players["maker"]?.elo)
    table.maker.session.resign(table.code) // again is harmless
    assertEquals(984, table.server.players["maker"]?.elo)
    // The server said it; an app that reports it back changes nothing.
    table.joiner.session.report(Outcome.resignation(winner = Side.white), ply = 3, to = table.code)
    assertNull(table.server.reports[table.code])
    assertEquals(InMemoryServer.Refused.reason("notPlaying"), runCatching { table.joiner.session.resign(table.code) }.exceptionOrNull())
  }

  /// Whoever is to move may resign, and a game against a guest still counts for neither.
  @Test
  fun testEitherPlayerMayResignOnEitherTurnAndAGameNobodyJoinedCannotBe() = runTest {
    val table = serverTable(guestJoins = true)

    table.joiner.session.resign(table.code)

    assertEquals(OnlineGame.End(kind = "resignation", winner = Side.black, ply = 0), table.game?.end)
    assertEquals(false, table.game?.rated)
    assertEquals(Elo.start, table.server.players["maker"]?.elo)

    val alone = table.maker.session.create()
    assertEquals(InMemoryServer.Refused.reason("notPlaying"), runCatching { table.maker.session.resign(alone.code) }.exceptionOrNull())
    assertEquals(OnlineGame.Status.waiting, table.server.games[alone.code]?.status)
  }

  /// The wire's own second game (`Tests/Support/Wire/README.md`): Bob offers a draw after two
  /// moves, Alice declines, Bob's second offer is too soon, and after a move each it is not.
  @Test
  fun testADrawOfferStandsUntilAnsweredOrMovedOnFromAndWaitsTwoMoves() = runTest {
    val table = serverTable()
    play(moves.take(2), at = table)

    table.joiner.session.draw(DrawAction.offer, `in` = table.code)
    runCurrent()
    assertEquals(Side.white, table.maker.game?.drawOffer)
    assertEquals("an offer ends nothing", OnlineGame.Status.playing, table.game?.status)
    table.joiner.session.draw(DrawAction.offer, `in` = table.code) // again is harmless

    table.maker.session.draw(DrawAction.decline, `in` = table.code)
    runCurrent()
    assertNull(table.joiner.game?.drawOffer)
    assertEquals(InMemoryServer.Refused.reason("tooSoon"), runCatching { table.joiner.session.draw(DrawAction.offer, `in` = table.code) }.exceptionOrNull())
    assertEquals(InMemoryServer.Refused.reason("noOffer"), runCatching { table.joiner.session.draw(DrawAction.accept, `in` = table.code) }.exceptionOrNull())

    play(moves.subList(2, 4), at = table)
    table.joiner.session.draw(DrawAction.offer, `in` = table.code)
    assertEquals(Side.white, table.game?.drawOffer)
    // Moving on is how a player says no without saying it: but the offer is the mover's opponent's.
    play(moves.subList(4, 5), at = table)
    assertEquals("the offerer's own move leaves the offer standing", Side.white, table.game?.drawOffer)
    play(moves.subList(5, 6), at = table)
    assertNull("Black moved on from it", table.game?.drawOffer)
    assertEquals(OnlineGame.Status.playing, table.game?.status)
  }

  @Test
  fun testADrawAgreedIsAHalfEachAndOfferingBackAcceptsIt() = runTest {
    val server = InMemoryServer(scope = this)
    server.putPlayer("maker", elo = 1100)
    server.putPlayer("joiner", elo = 1000)
    val maker = ServerDevice("maker", server)
    val joiner = ServerDevice("joiner", server)
    val code = maker.session.create().code
    joiner.session.join(code)

    maker.session.draw(DrawAction.offer, `in` = code)
    joiner.session.draw(DrawAction.offer, `in` = code) // while the other's stands, an offer accepts it

    val game = server.games[code]!!
    assertEquals(OnlineGame.End(kind = "agreement", winner = null, ply = 0), game.end)
    assertEquals(Outcome.agreement, game.end?.madeByPlayers)
    assertNull("no offer outlives the game", game.drawOffer)
    assertEquals(true, game.rated)
    assertEquals(Elo.rating(1100, against = 1000, scoring = 0.5), server.players["maker"]?.elo)
    assertEquals(Elo.rating(1000, against = 1100, scoring = 0.5), server.players["joiner"]?.elo)
    joiner.session.draw(DrawAction.accept, `in` = code) // a retry is harmless
    assertEquals(game, server.games[code])
  }

  /// A UI test's one device: the stand-in joins every game made, a moment later, and accepts any
  /// draw offered them.
  @Test
  fun testTheStandInJoinsAndAcceptsADraw() = runTest {
    val server = InMemoryServer(scope = this)
    server.putPlayer("ada", name = "Ada")
    server.standIn = "ada"
    val maker = ServerDevice("maker", server)

    val code = maker.session.create().code
    assertEquals(OnlineGame.Status.waiting, server.games[code]?.status)
    runCurrent()
    assertEquals("Ada", server.games[code]?.white?.name)

    maker.session.draw(DrawAction.offer, `in` = code)
    assertEquals(Side.black, server.games[code]?.drawOffer)
    runCurrent()
    assertEquals("agreement", server.games[code]?.end?.kind)
  }

  // MARK: - Players

  @Test
  fun testAPlayersProfileAndTheLeaderboard() = runTest {
    val photo = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xD9.toByte())
    val server = InMemoryServer(scope = this)
    server.putPlayer("ana", name = "Ana", country = "PL", elo = 1200, photo = photo)
    server.putPlayer("sam", elo = 1200)
    server.putPlayer("guest", name = "Guest", elo = null)
    val session = ServerDevice("kim", server).session

    assertEquals(PlayerProfile(name = "Ana", country = "PL", photo = PlayerPhoto.jpeg(photo)), session.profile(of = "ana"))
    assertNull(session.profile(of = "nobody"))
    assertEquals("1" , ServerDevice("ana", server).session.create().black.avatar)

    val board = session.leaderboard(limit = 2)
    assertEquals("best first, and of two alike the lower id", listOf("ana", "sam"), board.map { it.id })
    assertEquals(listOf("Ana", "Player"), board.map { it.name })
  }
}
