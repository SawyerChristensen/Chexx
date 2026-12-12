package com.owlorchard.hexchess

import java.net.URI
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

/// The live client against the real server's code, run on this Mac: `HexChessAPI`,
/// `WorkerAccountBackend`, `WorkerServer` and `GameSocket` over HTTP and sockets, as an Android
/// phone uses them. Skips itself unless `HEXCHESS_TEST_SERVER` names a server here
/// (`http://127.0.0.1:8787/v1` for `npm run dev` in `Backend/cloudflare`, which allows the made-up
/// players these sign in as: `DEV_AUTH`), and never reaches any other.
///
///     HEXCHESS_TEST_SERVER=http://127.0.0.1:8787/v1 ./gradlew :core:test --tests '*OnlineIntegrationTest'
class OnlineIntegrationTest {
  private val address: String? = System.getenv("HEXCHESS_TEST_SERVER")?.takeIf { it.isNotEmpty() }
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

  @Before
  fun onlyAServerOnThisMac() {
    assumeTrue("HEXCHESS_TEST_SERVER names no server: skipped", address != null)
    val host = URI(address!!).host
    require(host in setOf("127.0.0.1", "localhost", "::1", "[::1]")) { "A test reaches no server but one on this Mac: $address" }
  }

  @After
  fun stop() {
    scope.cancel()
  }

  /// A phone: its own secret, account and way to the games, and the game its socket last showed.
  private inner class Device {
    val api = HexChessAPI(base = address!!, secret = DeviceSecret.inMemory(), scope = scope)
    val account = WorkerAccountBackend(api)
    val server = WorkerServer(api)
    val shown = MutableStateFlow<OnlineGame?>(null)
    val id: String get() = account.player!!.id

    /// Signed in as a made-up player nobody has been before, who counts as a platform player.
    suspend fun signedIn(): Device {
      val name = "kt-" + (1..12).map { "abcdefghijklmnopqrstuvwxyz".random() }.joinToString("")
      val result = account.signIn(SignInProof.dev(name = name))
      assertEquals(SignInHappening.new, result.happened)
      assertEquals(name, result.player.name)
      return this
    }

    fun open(code: String) {
      scope.launch { server.changes(code).collect { shown.value = it } }
    }

    suspend fun until(what: String, test: (OnlineGame) -> Boolean): OnlineGame =
      withTimeoutOrNull(10_000) { shown.filterNotNull().first(test) } ?: throw AssertionError("Waited 10 s for $what: ${shown.value}")
  }

  private fun online(test: suspend () -> Unit) = runBlocking { withTimeout(90_000) { test() } }

  @Test
  fun testTwoPhonesPlayToMateOverSocketsAndTheServerRatesBoth() = online {
    val alice = Device().signedIn()
    val bob = Device().signedIn()
    assertEquals(setOf(AccountProvider.dev), alice.account.player?.providers)
    assertEquals(Elo.start, alice.account.player?.elo)
    assertEquals(alice.id, alice.api.playerID)

    val made = alice.server.create()
    assertEquals(Side.black, made.side(of = alice.id))
    alice.open(made.code)
    alice.until("the game as it stands") { it.status == OnlineGame.Status.waiting }

    val joined = bob.server.join(made.code)
    assertEquals(Side.white, joined.side(of = bob.id))
    bob.open(made.code)
    alice.until("Bob to join") { it.status == OnlineGame.Status.playing && it.white?.id == bob.id }
    assertEquals(OnlineLobbyFailure.gameIsFull, runCatching { Device().signedIn().server.join(made.code) }.exceptionOrNull())

    val moves = OnlineTestGames.blackMatesInEight
    moves.forEachIndexed { ply, move ->
      val (mover, other) = if (ply % 2 == 0) bob to alice else alice to bob
      mover.server.send(move, ply = ply, to = made.code)
      other.until("move ${ply + 1}") { it.moves.size == ply + 1 }
    }

    for (device in listOf(alice, bob)) {
      val over = device.until("the end and its ratings") { it.status == OnlineGame.Status.over && it.rated != null }
      assertEquals(moves, over.moves)
      assertEquals(OnlineGame.End(kind = "checkmate", winner = Side.black, ply = 16), over.end)
      assertEquals(true, over.rated)
      assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 1016), over.ratings?.get(Side.black))
      assertEquals(OnlineGame.Ratings.Change(before = 1000, after = 984), over.ratings?.get(Side.white))
      device.server.report(Outcome.checkmate(winner = Side.black), ply = 16, to = made.code)
    }
    assertEquals("both saw the server's end", true, alice.server.game(made.code)?.rated)
    assertEquals(1016, alice.account.refresh().elo)
    assertEquals(984, bob.account.refresh().elo)
    assertEquals(alice.account.player?.name, bob.server.profile(of = alice.id)?.name)
    val board = bob.server.leaderboard(limit = 100)
    assertEquals(board.map { it.elo }.sortedDescending(), board.map { it.elo })
  }

  @Test
  fun testADrawDeclinedAnOfferTooSoonAndAResignation() = online {
    val alice = Device().signedIn()
    val bob = Device().signedIn()
    val code = alice.server.create().code
    bob.server.join(code)
    alice.open(code)
    bob.open(code)
    alice.until("Bob to join") { it.status == OnlineGame.Status.playing }

    bob.server.draw(DrawAction.offer, `in` = code)
    alice.until("Bob's offer") { it.drawOffer == Side.white }
    alice.server.draw(DrawAction.decline, `in` = code)
    bob.until("the offer put away") { it.status == OnlineGame.Status.playing && it.drawOffer == null && it.white != null }
    assertEquals(ServerError.refused(status = 409, error = "refused"), runCatching { bob.server.draw(DrawAction.offer, `in` = code) }.exceptionOrNull())

    alice.server.resign(code)
    for (device in listOf(alice, bob)) {
      val over = device.until("the resignation") { it.status == OnlineGame.Status.over }
      assertEquals(Outcome.resignation(winner = Side.white), over.end?.madeByPlayers)
    }
    alice.server.resign(code) // again is harmless
  }

  /// What `GameSocket` leans on: the server sends the game first, answers the keep-alive's ping
  /// with a pong, and turns away, with a status to tell by, whoever is not in the game and
  /// whoever asks for a game that is not there, so that neither is tried again for ever.
  @Test
  fun testAGamesSocketAnswersAPingAndTurnsStrangersAway() = online {
    val alice = Device().signedIn()
    val code = alice.server.create().code

    val socket = alice.api.socket("games/$code/socket")
    val first = HexChessAPI.json.decodeFromString(GameFrame.serializer(), withTimeout(5_000) { socket.receive() })
    assertEquals(code, (first as GameFrame.game).game.code)
    assertTrue(socket.send("""{"t":"ping"}"""))
    val pong = withTimeout(5_000) { socket.receive() }
    assertEquals("""{"t":"pong"}""", pong)
    assertEquals(GameFrame.other, HexChessAPI.json.decodeFromString(GameFrame.serializer(), pong))
    socket.cancel()
    assertTrue("a socket cancelled says so to whoever waits on it", runCatching { socket.receive() }.isFailure)
    assertNull(socket.refusedStatus)

    val stranger = Device().signedIn()
    for (path in listOf("games/$code/socket", "games/QQQQQQ/socket")) {
      val refused = stranger.api.socket(path)
      assertTrue(path, runCatching { withTimeout(5_000) { refused.receive() } }.isFailure)
      assertTrue("$path: ${refused.refusedStatus}", refused.refusedStatus in setOf(403, 404))
    }
    alice.server.leave(code)
  }

  @Test
  fun testRandomMatchPairsTwoPhones() = online {
    val first = Device().signedIn()
    val second = Device().signedIn()
    val waiting = scope.async { first.server.findMatch() }
    delay(500)

    val code = second.server.findMatch()

    assertEquals(code, waiting.await())
    val game = first.server.game(code)!!
    assertTrue(game.isRandomMatch)
    assertEquals(setOf(first.id, second.id), setOf(game.black.id, game.white?.id))
    first.server.resign(code)
  }

  @Test
  fun testAGuestAProfileAchievementsADeviceAndAGameLeft() = online {
    val guest = Device()
    val came = guest.account.signIn(SignInProof.device)
    assertTrue(came.player.isGuest)
    assertNull(came.player.elo)
    // A session lost is found again with the device's secret, and nothing on screen.
    guest.api.sessionRefused()
    assertEquals(came.player.id, guest.account.refresh().id)

    val alice = Device().signedIn()
    alice.account.update(name = null, country = "NZ")
    assertEquals("NZ", alice.account.player?.country)
    alice.account.report(AchievementReport(unlocked = listOf("hexceptional_win"), progress = AchievementProgress(totalWins = 1, winningOpenings = listOf("f5f6"))))
    assertEquals(true, alice.account.player?.achievements?.get("hexceptional_win"))
    assertEquals(1, alice.account.refresh().progress.totalWins)
    // A Firebase Cloud Messaging token, as the server takes one from Android.
    alice.account.setDevice("kt-fcm:" + "A1b2_C3d4-".repeat(12), turnNotifications = true)

    val code = alice.server.create().code
    assertEquals(OnlineLobbyFailure.noSuchGame, runCatching { alice.server.join("QQQQQQ") }.exceptionOrNull())
    alice.server.leave(code)
    assertNull(alice.server.game(code))
    alice.server.leave(code) // gone already: nothing to leave

    // Signed out, the phone is a stranger to its account: a new guest.
    val before = alice.id
    alice.account.signOut()
    assertNotEquals(before, alice.id)
    assertTrue(alice.account.player!!.isGuest)
    assertFalse(alice.account.player!!.providers.contains(AccountProvider.dev))
  }
}
