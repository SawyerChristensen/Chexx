package com.owlorchard.hexchess

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import org.junit.Assert.assertEquals
import org.junit.Assert.fail

/// Someone signed in on a device, as the online code sees them.
class FakeOnlinePlayer(override val playerID: String?, override val isGuest: Boolean = false) : OnlinePlayer {
  var ratings: List<Int> = emptyList()
    private set

  override suspend fun signedIn(): String? = playerID

  override fun ratingChanged(to: Int) {
    ratings = ratings + to
  }
}

// ANDROID: there is no Live Activity, so no `SpyLiveActivity`: what the Swift's tests say of the
// Lock Screen is left out of these.

/// One phone: its player, its own saved settings and what it was asked to do.
///
/// Signed in as `playerID`, whom the server meets at the first request.
class OnlineDevice(playerID: String, on: InMemoryServer, isGuest: Boolean = false) {
  val player = FakeOnlinePlayer(playerID, isGuest = isGuest)
  val achievements = SpyAchievementService()
  val lastGame: LastOnlineGame = LastOnlineGame.inMemory()
  val lobby = OnlineLobby(
    services = OnlineMatch.Services(
      server = on.session { Pair(playerID, isGuest) }, player = player, achievements = achievements,
      lastGame = lastGame,
    ),
  )

  /// The game screen for `match`, without the sound, saves and the rest: the moves it makes go
  /// to the server, and its opponent's come from there.
  fun play(match: OnlineMatch): GameController {
    val mode = OnlineMode(match = match)
    val controller = GameController(
      game = match.startingGame, mode = mode,
      reactions = listOf(OnlineReaction(match = match, players = mode.players)),
    )
    match.begin()
    controller.start()
    return controller
  }
}

/// What a test starts and does not wait for: the Swift's `Task { … }`, on the tests' main thread
/// (`onMain`, in `GameTestDoubles`).
val testTasks: CoroutineScope get() = CoroutineScope(SupervisorJob() + Dispatchers.Main)

/// Lets the server's and the matches' coroutines run until `until`, for at most two seconds.
suspend fun waitFor(what: String, until: () -> Boolean) {
  for (turn in 0 until 1000) {
    if (until()) return
    delay(2)
  }
  if (!until()) throw AssertionError("timed out waiting for $what")
}

/// Fails unless `body` throws `expected`.
suspend fun assertFails(with: OnlineLobbyFailure, body: suspend () -> Any?) {
  try {
    body()
    fail("expected $with")
  } catch (failure: OnlineLobbyFailure) {
    assertEquals(with, failure)
  }
}
