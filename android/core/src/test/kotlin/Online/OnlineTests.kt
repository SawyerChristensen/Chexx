package com.owlorchard.hexchess

import java.io.File
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/// The games these tests play: the one the wire's examples record (`game-over.json`), in which
/// Bob, White, is mated by Alice at the 16th move.
internal object OnlineTestGames {
  val blackMatesInEight: List<Move> by lazy { WireExamples.decode<OnlineGame>("game-over").moves }

  fun replay(moves: List<Move>): Game = Game(Variant.glinski, replaying = moves)
}

/// A device: its session, and every game its watch has shown it.
internal class ServerDevice(val id: String, server: InMemoryServer, isGuest: Boolean = false) {
  val session = server.session { id to isGuest }
  val shown = mutableListOf<OnlineGame>()
  val game: OnlineGame? get() = shown.lastOrNull()
  private var watch: OnlineWatch? = null

  fun open(code: String) {
    watch = session.watch(code) { shown.add(it) }
  }

  fun close() {
    watch?.cancel()
    watch = null
  }
}

/// A game Ana made and Sam joined, each watching it.
internal class ServerTable(val server: InMemoryServer, val maker: ServerDevice, val joiner: ServerDevice, val code: String) {
  val game: OnlineGame? get() = server.games[code]
}

@OptIn(ExperimentalCoroutinesApi::class)
internal suspend fun TestScope.serverTable(guestJoins: Boolean = false): ServerTable {
  val server = InMemoryServer(scope = this)
  server.putPlayer("maker", name = "Ana", country = "PL")
  server.putPlayer("joiner", name = "Sam", elo = if (guestJoins) null else Elo.start)
  val maker = ServerDevice("maker", server)
  val joiner = ServerDevice("joiner", server, isGuest = guestJoins)
  val code = maker.session.create().code
  maker.open(code)
  joiner.session.join(code)
  joiner.open(code)
  runCurrent()
  return ServerTable(server, maker, joiner, code)
}

/// Plays `moves` from the two devices in turn, White's first, each seeing the other's.
@OptIn(ExperimentalCoroutinesApi::class)
internal suspend fun TestScope.play(moves: List<Move>, at: ServerTable) {
  for (move in moves) {
    val ply = at.game!!.moves.size
    val (mover, other) = if (ply % 2 == 0) at.joiner to at.maker else at.maker to at.joiner
    mover.session.send(move, ply = ply, to = at.code)
    runCurrent()
    assertEquals("move ${ply + 1} reached the other device", ply + 1, other.game?.moves?.size)
  }
}

/// Online play against the in-memory server, which keeps the Hex Chess server's rules: seats,
/// ratings the server works out, and whole games between two devices, each asking through its own
/// session. What goes over the wire to the real server is `WireTests`'s; the lobby and a match on
/// screen are the app's (`OnlineLobby`, `OnlineMatch`), tested there.
@OptIn(ExperimentalCoroutinesApi::class)
class OnlineTests {
  private val moves get() = OnlineTestGames.blackMatesInEight

  // MARK: - Ratings

  /// Every rating change phase 0 recorded from 1.x.
  @Test
  fun testRatingsChangeAs1xChangedThem() {
    @Serializable
    data class Change(val a: Int, val b: Int, val newA: Int, val newB: Int, val score: Double)
    val fixture = File(WireExamples.repo, "Tests/Support/Fixtures/v1-elo.json").readText()
    val changes = HexChessAPI.json.decodeFromString(ListSerializer(Change.serializer()), fixture)
    assertFalse(changes.isEmpty())

    for (change in changes) {
      assertEquals("$change", change.newA, Elo.rating(change.a, against = change.b, scoring = change.score))
      assertEquals("$change", change.newB, Elo.rating(change.b, against = change.a, scoring = 1 - change.score))
    }
  }

  // MARK: - Seats

  @Test
  fun testANewGameSeatsItsMakerAsBlack() = runTest {
    val server = InMemoryServer(scope = this)
    server.putPlayer("maker", name = "Ana", elo = 1234)

    val made = ServerDevice("maker", server).session.create()

    val game = server.games[made.code]!!
    assertEquals(OnlineGame.Status.waiting, game.status)
    assertEquals("maker", game.black.id)
    assertEquals(1234, game.black.rating)
    assertNull(game.white)
    assertEquals("whoever makes a game plays Black", Side.black, made.side(of = "maker"))
    assertNull(made.opponent(of = "maker"))
    assertEquals(6, made.code.length)
    assertTrue(made.code.all { it in 'A'..'Z' })
  }

  @Test
  fun testJoiningTakesWhite() = runTest {
    val server = InMemoryServer(scope = this)
    val made = ServerDevice("maker", server).session.create()

    val joined = ServerDevice("joiner", server).session.join(made.code)

    assertEquals(Side.white, joined.side(of = "joiner"))
    assertEquals("maker", joined.opponent(of = "joiner")?.id)
    val game = server.games[made.code]!!
    assertEquals(OnlineGame.Status.playing, game.status)
    assertEquals("joiner", game.white?.id)
    assertEquals("a player the server has not seen starts at 1000", Elo.start, game.white?.rating)
  }

  @Test
  fun testAFullGameCannotBeJoinedButItsPlayersCanCarryOn() = runTest {
    val server = InMemoryServer(scope = this)
    val made = ServerDevice("maker", server).session.create()
    val joiner = ServerDevice("joiner", server)
    joiner.session.join(made.code)

    assertEquals(OnlineLobbyFailure.gameIsFull, runCatching { ServerDevice("third", server).session.join(made.code) }.exceptionOrNull())
    assertEquals(OnlineLobbyFailure.noSuchGame, runCatching { joiner.session.join("NOSUCH") }.exceptionOrNull())
    val again = joiner.session.join(made.code)

    assertEquals("a game's code again carries on with it", Side.white, again.side(of = "joiner"))
    assertEquals("joiner", server.games[made.code]?.white?.id)
  }

  @Test
  fun testAGameNobodyJoinedGoesWhenItsMakerLeavesAndOneJoinedStays() = runTest {
    val server = InMemoryServer(scope = this)
    val maker = ServerDevice("maker", server)
    val first = maker.session.create()

    ServerDevice("other", server).session.leave(first.code)
    assertNotNull("only its maker's to leave", server.games[first.code])
    maker.session.leave(first.code)
    assertNull(server.games[first.code])
    assertNull(maker.session.game(first.code))

    val second = maker.session.create()
    ServerDevice("joiner", server).session.join(second.code)
    maker.session.leave(second.code)
    assertNotNull("a game someone joined stays, to come back to", server.games[second.code])
  }

  @Test
  fun testWithoutAPlayerThereIsNoOnlinePlay() = runTest {
    val server = InMemoryServer(scope = this)
    val nobody = server.session { null }

    assertEquals(OnlineLobbyFailure.noPlayer, runCatching { nobody.create() }.exceptionOrNull())
    assertTrue(server.games.isEmpty())
  }

  @Test
  fun testMatchmakingPairsTheFirstToWaitAsBlack() = runTest {
    val server = InMemoryServer(scope = this)
    server.codes = listOf("RANDOM")
    val first = ServerDevice("first", server)
    val second = ServerDevice("second", server)
    val waiting = async { first.session.findMatch() }
    runCurrent()
    assertEquals(listOf("first"), server.waitingInQueue)

    val white = second.session.findMatch()
    val black = waiting.await()

    assertEquals(listOf("RANDOM", "RANDOM"), listOf(black, white))
    val game = server.games["RANDOM"]!!
    assertEquals(Side.black, game.side(of = "first"))
    assertEquals(Side.white, game.side(of = "second"))
    assertEquals(OnlineGame.Status.playing, game.status)
    assertTrue(game.isRandomMatch)
    assertEquals("both left the queue", emptyList<String>(), server.waitingInQueue)
  }

  @Test
  fun testGivingUpTheSearchLeavesTheQueue() = runTest {
    val server = InMemoryServer(scope = this)
    val device = ServerDevice("alone", server)
    val search = launch { device.session.findMatch() }
    runCurrent()
    assertEquals(listOf("alone"), server.waitingInQueue)

    search.cancel()
    search.join()

    assertTrue(search.isCancelled)
    assertEquals(emptyList<String>(), server.waitingInQueue)
  }

  // MARK: - Whole games

  @Test
  fun testTwoDevicesPlayToMateAndTheServerRatesBoth() = runTest {
    val table = serverTable()
    assertEquals("the maker sees someone join", "Sam", table.maker.game?.opponent(of = "maker")?.name)
    assertEquals("PL", table.joiner.game?.opponent(of = "joiner")?.country)

    play(moves, at = table)

    for (device in listOf(table.maker, table.joiner)) {
      val game = device.game!!
      assertEquals(OnlineGame.Status.over, game.status)
      assertEquals(OnlineGame.End(kind = "checkmate", winner = Side.black, ply = 16), game.end)
      assertEquals(Outcome.checkmate(winner = Side.black), OnlineTestGames.replay(game.moves).outcome)
      assertEquals(true, game.rated)
      assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 1016), game.ratings?.get(Side.black))
      assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 984), game.ratings?.get(Side.white))
    }
    assertEquals(1016, table.server.players["maker"]?.elo)
    assertEquals(984, table.server.players["joiner"]?.elo)

    val seen = Outcome.checkmate(winner = Side.black)
    table.maker.session.report(seen, ply = 16, to = table.code)
    table.joiner.session.report(seen, ply = 16, to = table.code)
    assertEquals(mapOf(Side.white to "checkmate black", Side.black to "checkmate black"), table.server.reports[table.code])
    assertEquals("both saw the server's end", true, table.game?.rated)
    assertEquals(listOf("maker", "joiner"), table.server.leaderboard(limit = 10).map { it.id })
    assertEquals(listOf(1016, 984), table.maker.session.leaderboard(limit = 10).map { it.elo })
  }

  /// A watcher hears of a change after the request that made it, never during it, and no more
  /// once its watch is cancelled.
  @Test
  fun testAWatchHearsAfterTheRequestAndNotOnceCancelled() = runTest {
    val server = InMemoryServer(scope = this)
    val maker = ServerDevice("maker", server)
    val code = maker.session.create().code

    maker.open(code)
    assertEquals(0, maker.shown.size)
    runCurrent()
    assertEquals(listOf(OnlineGame.Status.waiting), maker.shown.map { it.status })

    ServerDevice("joiner", server).session.join(code)
    assertEquals(1, maker.shown.size)
    runCurrent()
    assertEquals(OnlineGame.Status.playing, maker.game?.status)

    maker.close()
    server.play(moves[0], ply = 0, `in` = code, by = "joiner")
    runCurrent()
    assertEquals(0, maker.game?.moves?.size)
  }

  /// `changes` is `watch` as a flow: the game as it stands, then each change.
  @Test
  fun testAGamesChangesAsAFlow() = runTest {
    val server = InMemoryServer(scope = this)
    val maker = ServerDevice("maker", server)
    val code = maker.session.create().code
    val heard = mutableListOf<OnlineGame>()
    val listening = launch { maker.session.changes(code).toList(heard) }
    runCurrent()

    ServerDevice("joiner", server).session.join(code)
    runCurrent()
    listening.cancel()
    listening.join()

    assertEquals(listOf(OnlineGame.Status.waiting, OnlineGame.Status.playing), heard.map { it.status })
  }

  /// A guest has no rating, so a game against one counts for neither player.
  @Test
  fun testAGameAgainstAGuestCountsForNeither() = runTest {
    val table = serverTable(guestJoins = true)

    play(moves, at = table)

    assertEquals(false, table.game?.rated)
    assertNull(table.game?.ratings)
    assertNull(table.server.players["joiner"]?.elo)
    assertEquals(1000, table.server.players["maker"]?.elo)
    assertEquals("a guest is on no leaderboard", listOf("maker"), table.server.leaderboard(limit = 10).map { it.id })
  }

  /// The same two players: three rated games, and then the rest of the day's are not.
  @Test
  fun testTheSameTwoPlayersGetThreeRatedGames() = runTest {
    val server = InMemoryServer(scope = this)
    server.putPlayer("ana")
    server.putPlayer("sam")
    val rated = mutableListOf<Boolean?>()

    repeat(4) {
      val code = server.create(by = "ana").code
      server.join(code, by = "sam")
      moves.forEachIndexed { ply, move -> server.play(move, ply = ply, `in` = code, by = if (ply % 2 == 0) "sam" else "ana") }
      rated.add(server.games[code]?.rated)
    }

    assertEquals(listOf(true, true, true, false), rated)
    assertEquals(3, InMemoryServer.ratedGamesPerPair)
  }

  /// The server takes a move only from the side to move, in order, and only a legal one.
  @Test
  fun testTheServerRefusesWhatTheRulesDoNot() = runTest {
    val server = InMemoryServer(scope = this)
    val code = server.create(by = "ana").code
    server.join(code, by = "sam")
    val first = moves[0]

    assertEquals(InMemoryServer.Refused.reason("notYourTurn"), runCatching { server.play(first, ply = 0, `in` = code, by = "ana") }.exceptionOrNull())
    assertEquals(InMemoryServer.Refused.reason("ply"), runCatching { server.play(first, ply = 1, `in` = code, by = "sam") }.exceptionOrNull())
    assertEquals(InMemoryServer.Refused.reason("illegal"), runCatching { server.play(moves[1], ply = 0, `in` = code, by = "sam") }.exceptionOrNull())
    assertEquals(InMemoryServer.Refused.reason("notYourGame"), runCatching { server.play(first, ply = 0, `in` = code, by = "kim") }.exceptionOrNull())
    assertThrows(InMemoryServer.Refused::class.java) { server.play(first, ply = 0, `in` = "NOSUCH", by = "sam") }

    server.play(first, ply = 0, `in` = code, by = "sam")
    server.play(first, ply = 0, `in` = code, by = "sam") // the same move again is harmless
    assertEquals(listOf(first), server.games[code]?.moves)
  }

  /// An app that says the game is over while the server's goes on: the game ends, disputed.
  @Test
  fun testAnEndTheServerDidNotSeeIsDisputed() = runTest {
    val server = InMemoryServer(scope = this)
    val code = server.create(by = "ana").code
    server.join(code, by = "sam")

    server.report(Outcome.checkmate(winner = Side.white), ply = 0, `in` = code, by = "sam")

    assertEquals(OnlineGame.Status.over, server.games[code]?.status)
    assertEquals("disputed", server.games[code]?.end?.kind)
    assertEquals(false, server.games[code]?.rated)
  }

  /// An app that saw another end than the server's, after it: the ratings are taken back.
  @Test
  fun testAnotherEndAfterTheServersTakesTheRatingsBack() = runTest {
    val table = serverTable()
    play(moves, at = table)
    assertEquals(1016, table.maker.game?.ratings?.get(Side.black)?.after)

    table.joiner.session.report(Outcome.repetition, ply = 17, to = table.code)
    runCurrent()

    assertEquals(false, table.maker.game?.rated)
    assertNull(table.maker.game?.ratings)
    assertEquals(1000, table.server.players["maker"]?.elo)
    assertEquals(1000, table.server.players["joiner"]?.elo)
  }
}
