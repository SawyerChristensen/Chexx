package com.owlorchard.hexchess

import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/// Online play against the in-memory server, which keeps the Hex Chess server's rules: the lobby,
/// ratings the server works out, and whole games between two devices. What goes over the wire to
/// the real server is `WireTests`'s.
///
/// ANDROID: what the Swift's tests say of the Lock Screen's Live Activity is left out, there being
/// none (`testTheLockScreenShowsAFriendsPhotoButNotAStrangers` whole).
class OnlineTests {
  // MARK: - Ratings

  @Serializable
  private data class Change(val a: Int, val b: Int, val newA: Int, val newB: Int, val score: Double)

  /// Every rating change phase 0 recorded from 1.x.
  @Test
  fun testRatingsChangeAs1xChangedThem() {
    val fixture = File(repository(), "Tests/Support/Fixtures/v1-elo.json")
    val changes = Json { ignoreUnknownKeys = true }.decodeFromString<List<Change>>(fixture.readText())
    assertFalse(changes.isEmpty())

    for (change in changes) {
      assertEquals("$change", change.newA, Elo.rating(change.a, against = change.b, scoring = change.score))
      assertEquals("$change", change.newB, Elo.rating(change.b, against = change.a, scoring = 1 - change.score))
    }
  }

  @Test
  fun testTheRatingLineSignsTheChangeAndTellsAGuestToSignIn() {
    assertEquals("Your ELO rating changed from 1200 to 1216 (+16)", OnlineMatch.RatingChange.changed(from = 1200, to = 1216).text)
    assertTrue(OnlineMatch.RatingChange.changed(from = 1200, to = 1184).text.endsWith("(-16)"))
    assertTrue(OnlineMatch.RatingChange.changed(from = 1200, to = 1200).text.endsWith("(+0)"))
    assertEquals("Sign in to track your ELO rating", OnlineMatch.RatingChange.guest.text)
    assertEquals("", OnlineMatch.RatingChange.unknown.text)
  }

  // MARK: - The lobby

  @Test
  fun testANewGameSeatsItsMakerAsBlack() = onMain {
    val server = InMemoryServer()
    server.putPlayer("maker", name = "Ana", elo = 1234)
    val maker = OnlineDevice("maker", on = server)

    val match = maker.lobby.create()

    val game = server.games[match.code]!!
    assertEquals(OnlineGame.Status.waiting, game.status)
    assertEquals("maker", game.black.id)
    assertEquals(1234, game.black.rating)
    assertNull(game.white)
    assertEquals("whoever makes a game plays Black", Side.black, match.side)
    assertNull(match.opponentID)
    assertEquals(6, match.code.length)
    assertTrue(match.code.all { it in "ABCDEFGHIJKLMNOPQRSTUVWXYZ" })
    assertEquals(match.code, maker.lastGame.code)
  }

  @Test
  fun testJoiningTakesWhite() = onMain {
    val server = InMemoryServer()
    val made = OnlineDevice("maker", on = server).lobby.create()

    val joined = OnlineDevice("joiner", on = server).lobby.join(made.code.lowercase())

    assertEquals(Side.white, joined.side)
    assertEquals("maker", joined.opponentID)
    val game = server.games[made.code]!!
    assertEquals(OnlineGame.Status.playing, game.status)
    assertEquals("joiner", game.white?.id)
    assertEquals("a player the server has not seen starts at 1000", Elo.start, game.white?.rating)
  }

  @Test
  fun testAFullGameCannotBeJoinedButItsPlayersCanCarryOn() = onMain {
    val server = InMemoryServer()
    val made = OnlineDevice("maker", on = server).lobby.create()
    val joiner = OnlineDevice("joiner", on = server)
    joiner.lobby.join(made.code)

    assertFails(with = OnlineLobbyFailure.gameIsFull) { OnlineDevice("third", on = server).lobby.join(made.code) }
    assertFails(with = OnlineLobbyFailure.noSuchGame) { joiner.lobby.join("NOSUCH") }
    assertFails(with = OnlineLobbyFailure.noSuchGame) { joiner.lobby.join("") }
    val again = joiner.lobby.join(made.code)

    assertEquals("typing in a game's code again carries on with it", Side.white, again.side)
    assertEquals("joiner", server.games[made.code]?.white?.id)
  }

  @Test
  fun testANewGameLeavesTheLastAndADiscardedOneGoes() = onMain {
    val server = InMemoryServer()
    val maker = OnlineDevice("maker", on = server)
    val first = maker.lobby.create()

    val second = maker.lobby.create()

    assertNull("a game nobody joined goes when its maker makes another", server.games[first.code])
    assertNotNull(server.games[second.code])

    maker.lobby.discard(second)

    waitFor("the unjoined game to go") { server.games[second.code] == null }
    assertNull(maker.lastGame.code)
    assertFalse(maker.lobby.hasGameToResume)
  }

  /// Leaving a game someone joined leaves it on the server, to come back to.
  @Test
  fun testAGameSomeoneJoinedStaysWhenItsScreenCloses() = onMain {
    val server = InMemoryServer()
    val maker = OnlineDevice("maker", on = server)
    val made = maker.lobby.create()
    OnlineDevice("joiner", on = server).lobby.join(made.code)
    maker.play(made)
    waitFor("the maker to see someone join") { made.opponentID != null }

    made.leave()

    assertNotNull(server.games[made.code])
    assertEquals(made.code, maker.lastGame.code)
  }

  @Test
  fun testResumingStartsFromTheServersMovesAndForgetsAGameThatHasGone() = onMain {
    val server = InMemoryServer()
    val maker = OnlineDevice("maker", on = server)
    val made = maker.lobby.create()
    OnlineDevice("joiner", on = server).lobby.join(made.code)
    val moves = TestGames.whiteMatesInNine.take(3)
    for ((ply, move) in moves.withIndex()) {
      server.play(move, ply = ply, made.code, by = if (ply % 2 == 0) "joiner" else "maker")
    }
    assertTrue(maker.lobby.hasGameToResume)

    val resumed = maker.lobby.resume()

    assertEquals(Side.black, resumed.side)
    assertEquals(moves, resumed.startingMoves)
    assertEquals("joiner", resumed.opponentID)

    server.removeGame(made.code)
    assertFails(with = OnlineLobbyFailure.noSuchGame) { maker.lobby.resume() }
    assertNull(maker.lastGame.code)
    assertFalse(maker.lobby.hasGameToResume)
  }

  /// A turn notification names a game; one this player is not in opens nothing.
  @Test
  fun testOpeningANotifiedGame() = onMain {
    val server = InMemoryServer()
    val made = OnlineDevice("maker", on = server).lobby.create()
    val joiner = OnlineDevice("joiner", on = server)
    joiner.lobby.join(made.code)
    val elsewhere = OnlineDevice("elsewhere", on = server)

    val opened = joiner.lobby.open(made.code)

    assertEquals(Side.white, opened.side)
    assertFails(with = OnlineLobbyFailure.noSuchGame) { elsewhere.lobby.open(made.code) }
    assertNull(elsewhere.lastGame.code)
  }

  @Test
  fun testWithoutAPlayerThereIsNoOnlinePlay() = onMain {
    val server = InMemoryServer()
    val services = OnlineMatch.Services(
      server = server.session { null }, player = FakeOnlinePlayer(null), achievements = SpyAchievementService(),
      lastGame = LastOnlineGame.inMemory(),
    )
    val lobby = OnlineLobby(services = services)

    assertFails(with = OnlineLobbyFailure.noPlayer) { lobby.create() }
    assertTrue(server.games.isEmpty())
  }

  @Test
  fun testMatchmakingPairsTheFirstToWaitAsBlack() = onMain {
    val server = InMemoryServer()
    server.codes = listOf("RANDOM")
    val first = OnlineDevice("first", on = server)
    val second = OnlineDevice("second", on = server)

    val waiting = testTasks.async { first.lobby.findRandomMatch() }
    waitFor("the first player to wait") { server.waitingInQueue == listOf("first") }
    val white = second.lobby.findRandomMatch()
    val black = waiting.await()

    assertEquals(listOf("RANDOM", "RANDOM"), listOf(black.code, white.code))
    assertEquals(Side.black, black.side)
    assertEquals(Side.white, white.side)
    assertTrue(black.isRandomMatch && white.isRandomMatch)
    assertEquals("both left the queue", emptyList<String>(), server.waitingInQueue)
    assertEquals("RANDOM", first.lastGame.code)
  }

  @Test
  fun testGivingUpTheSearchLeavesTheQueue() = onMain {
    val server = InMemoryServer()
    val device = OnlineDevice("alone", on = server)
    val search = testTasks.async { device.lobby.findRandomMatch() }
    waitFor("the search to start") { server.waitingInQueue == listOf("alone") }

    search.cancel()

    try {
      search.await()
      fail("nobody else was looking")
    } catch (_: CancellationException) {
    }
    assertEquals(emptyList<String>(), server.waitingInQueue)
  }

  // MARK: - Whole games

  @Test
  fun testTwoDevicesPlayToMateAndTheServerRatesBoth() = onMain {
    val server = InMemoryServer()
    server.putPlayer("maker", name = "Ana", country = "PL")
    server.putPlayer("joiner", name = "Sam")
    val maker = OnlineDevice("maker", on = server)
    val joiner = OnlineDevice("joiner", on = server)
    val made = maker.lobby.create()
    val black = maker.play(made)
    val joined = joiner.lobby.join(made.code)
    val white = joiner.play(joined)

    waitFor("the maker to see someone join") { made.opponent != null }
    assertEquals("Sam", made.opponent?.name)
    assertEquals("someone joined a game made here", listOf(AchievementID.friendlyHexchange), maker.achievements.unlocked)

    play(TestGames.whiteMatesInNine, white = white, black = black)

    assertEquals(Side.white, white.game.outcome?.winner)
    assertEquals(Side.white, black.game.outcome?.winner)
    waitFor("both ratings") { joined.rating != OnlineMatch.RatingChange.unknown && made.rating != OnlineMatch.RatingChange.unknown }
    assertEquals(OnlineMatch.RatingChange.changed(from = 1000, to = 1016), joined.rating)
    assertEquals(OnlineMatch.RatingChange.changed(from = 1000, to = 984), made.rating)
    assertEquals(1016, server.players["joiner"]?.elo)
    assertEquals(984, server.players["maker"]?.elo)
    assertEquals(listOf(1016), joiner.player.ratings)
    assertEquals(listOf(984), maker.player.ratings)
    waitFor("both ends reported") { server.reports[made.code]?.size == 2 }
    assertEquals(mapOf(Side.white to "checkmate white", Side.black to "checkmate white"), server.reports[made.code])
    assertEquals("both saw the server's end", true, server.games[made.code]?.rated)
    assertNull(maker.lastGame.code)
    assertNull(joiner.lastGame.code)
  }

  /// A guest has no rating, so a game against one counts for neither player.
  @Test
  fun testAGameAgainstAGuestCountsForNeither() = onMain {
    val server = InMemoryServer()
    server.putPlayer("maker", name = "Ana")
    val maker = OnlineDevice("maker", on = server)
    val guest = OnlineDevice("guest", on = server, isGuest = true)
    val made = maker.lobby.create()
    val black = maker.play(made)
    val joined = guest.lobby.join(made.code)
    val white = guest.play(joined)

    play(TestGames.whiteMatesInNine, white = white, black = black)

    waitFor("the guest to be told") { joined.rating == OnlineMatch.RatingChange.guest }
    waitFor("both ends reported") { server.reports[made.code]?.size == 2 }
    assertEquals(false, server.games[made.code]?.rated)
    assertNull(server.players["guest"]?.elo)
    assertEquals(1000, server.players["maker"]?.elo)
    assertEquals(OnlineMatch.RatingChange.unknown, made.rating)
    assertEquals(emptyList<Int>(), guest.player.ratings)
    assertEquals(emptyList<Int>(), maker.player.ratings)
  }

  /// The same two players: three rated games, and then the rest of the day's are not.
  @Test
  fun testTheSameTwoPlayersGetThreeRatedGames() = onMain {
    val server = InMemoryServer()
    server.putPlayer("ana")
    server.putPlayer("sam")
    val rated = mutableListOf<Boolean?>()
    for (game in 0 until 4) {
      val code = server.create(by = "ana").code
      server.join(code, by = "sam")
      for ((ply, move) in TestGames.whiteMatesInNine.withIndex()) {
        server.play(move, ply = ply, code, by = if (ply % 2 == 0) "sam" else "ana")
      }
      rated.add(server.games[code]?.rated)
    }

    assertEquals(listOf<Boolean?>(true, true, true, false), rated)
    assertEquals(3, InMemoryServer.ratedGamesPerPair)
  }

  /// The server takes a move only from the side to move, in order, and only a legal one.
  @Test
  fun testTheServerRefusesWhatTheRulesDoNot() = onMain {
    val server = InMemoryServer()
    val code = server.create(by = "ana").code
    server.join(code, by = "sam")
    val first = TestGames.whiteMatesInNine[0]

    assertThrows(Exception::class.java) { server.play(first, ply = 0, code, by = "ana") }
    assertThrows(Exception::class.java) { server.play(first, ply = 1, code, by = "sam") }
    assertThrows(Exception::class.java) { server.play(TestGames.whiteMatesInNine[1], ply = 0, code, by = "sam") }
    assertThrows(Exception::class.java) { server.play(first, ply = 0, code, by = "kim") }
    server.play(first, ply = 0, code, by = "sam")
    // The same move again is harmless.
    server.play(first, ply = 0, code, by = "sam")
    assertEquals(listOf(first), server.games[code]?.moves)
  }

  /// An app that says the game is over while the server's goes on: the game ends, disputed.
  @Test
  fun testAnEndTheServerDidNotSeeIsDisputed() = onMain {
    val server = InMemoryServer()
    val code = server.create(by = "ana").code
    server.join(code, by = "sam")

    server.report(Outcome.checkmate(winner = Side.white), ply = 0, code, by = "sam")

    assertEquals(OnlineGame.Status.over, server.games[code]?.status)
    assertEquals("disputed", server.games[code]?.end?.kind)
    assertEquals(false, server.games[code]?.rated)
  }

  /// An app that saw another end than the server's, after it: the ratings are taken back, and
  /// the device that had shown its change shows none.
  @Test
  fun testAnotherEndAfterTheServersTakesTheRatingsBack() = onMain {
    val server = InMemoryServer()
    val maker = OnlineDevice("maker", on = server)
    val made = maker.lobby.create()
    made.begin()
    OnlineDevice("joiner", on = server).lobby.join(made.code)
    for ((ply, move) in TestGames.whiteMatesInNine.withIndex()) {
      server.play(move, ply = ply, made.code, by = if (ply % 2 == 0) "joiner" else "maker")
    }
    waitFor("the maker's rating") { made.rating == OnlineMatch.RatingChange.changed(from = 1000, to = 984) }

    server.report(Outcome.repetition, ply = 17, made.code, by = "joiner")

    waitFor("the change taken back") { made.rating == OnlineMatch.RatingChange.unknown }
    assertEquals(listOf(984, 1000), maker.player.ratings)
    assertEquals(1000, server.players["maker"]?.elo)
    assertEquals(1000, server.players["joiner"]?.elo)
  }

  // MARK: - Helpers

  /// Plays `moves` on the two devices' boards, each waiting for the other to see it.
  private suspend fun play(moves: List<Move>, white: GameController, black: GameController) {
    for ((ply, move) in moves.withIndex()) {
      val (mover, other) = if (ply % 2 == 0) Pair(white, black) else Pair(black, white)
      mover.play(move)
      assertEquals(ply + 1, mover.game.moves.size)
      waitFor("move ${ply + 1} to reach the other device") { other.game.moves.size == ply + 1 }
    }
  }
}

/// The iOS project, whose fixtures the tests read where they are (PORTING.md §2).
private fun repository(): File {
  System.getProperty("hexchess.repo")?.let { return File(it) }
  var folder: File? = File("").absoluteFile
  while (folder != null && !File(folder, "Package.swift").exists()) folder = folder.parentFile
  return folder ?: error("The iOS project was not found above ${File("").absolutePath}")
}
