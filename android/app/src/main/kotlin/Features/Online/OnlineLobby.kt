package com.owlorchard.hexchess

import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

/// Where online games begin: making a code, joining one, resuming, or being paired with a stranger.
/// Each gives an `OnlineMatch` for the game screen.
///
/// Main thread only, as the Swift's is `@MainActor`. The Swift's `OnlineLobby.Failure` is
/// `OnlineLobbyFailure`, in `:core`, whose servers throw it.
class OnlineLobby(private val services: OnlineMatch.Services) {
  /// Whether there is a game to offer to resume. It changes as games are made, left and ended.
  val hasGameToResume: Boolean get() = services.lastGame.code != null

  /// The code of the game this device was last in, as one made on Host's page.
  val lastGameCode: String? get() = services.lastGame.code

  /// The last game this device made since launch. A new one leaves it on the server, as 1.x
  /// deleted it, so a game cannot be left waiting for ever.
  private var lastCode: String? = null

  private val server: OnlineServer get() = services.server

  /// Who plays from this device, if anyone has signed in yet, even as a guest.
  val playerID: String? get() = services.player.playerID

  /// The best-rated players, best first.
  suspend fun leaderboard(): List<LeaderboardEntry> = server.leaderboard(limit = 100)

  /// A player as the server knows them now, for a game opened from its link (`GameReplay`). Nil
  /// for nobody of that id, and where the server cannot be asked: no network, or nobody signed
  /// in here yet, not even as a guest.
  suspend fun profile(of: String): PlayerProfile? {
    services.player.signedIn() ?: return null
    return try {
      server.profile(of = of)
    } catch (error: CancellationException) {
      throw error
    } catch (_: Exception) {
      null
    }
  }

  // MARK: - Starting a game

  /// A new game, waiting for someone to join with its code. Its maker plays Black.
  suspend fun create(): OnlineMatch {
    val me = currentPlayer()
    lastCode?.let { last ->
      lastCode = null
      try {
        server.leave(last)
      } catch (error: CancellationException) {
        throw error
      } catch (_: Exception) {
      }
    }
    val game = server.create()
    lastCode = game.code
    return started(game, me)
  }

  /// Takes the other seat of the game with this code, as White. The code of a game the player
  /// is in already carries on with it.
  suspend fun join(code: String): OnlineMatch {
    val me = currentPlayer()
    if (code.isEmpty()) throw OnlineLobbyFailure.noSuchGame
    return started(server.join(code.uppercase()), me)
  }

  /// The game this device was last in. One that is gone, or that this player is not in, is
  /// forgotten.
  suspend fun resume(): OnlineMatch = resume(isNewHere = false)

  private suspend fun resume(isNewHere: Boolean): OnlineMatch {
    val me = currentPlayer()
    val code = services.lastGame.code ?: throw OnlineLobbyFailure.noSuchGame
    val game = server.game(code)
    if (game == null || game.side(of = me) == null) {
      forget()
      throw OnlineLobbyFailure.noSuchGame
    }
    return started(game, me, isNewHere = isNewHere)
  }

  /// Waits until the server pairs this player with someone, then opens that game. Cancelling
  /// the coroutine leaves the queue.
  suspend fun findRandomMatch(): OnlineMatch {
    currentPlayer()
    val code = server.findMatch()
    currentCoroutineContext().ensureActive()
    services.lastGame.code = code
    return resume()
  }

  /// A game made with `create()` that is not going to be played after all.
  fun discard(match: OnlineMatch) {
    match.leave()
  }

  /// Opens the game a notification was about.
  suspend fun open(code: String): OnlineMatch {
    val isNewHere = services.lastGame.code != code
    services.lastGame.code = code
    return resume(isNewHere = isNewHere)
  }

  // MARK: - Helpers

  /// - Parameter isNewHere: the game is not the one this device was last in; nil to see for
  ///   itself. The game a device was last in is forgotten when it ends on that device's screen,
  ///   so one still remembered has an end its player has not been shown.
  private fun started(game: OnlineGame, me: String, isNewHere: Boolean? = null): OnlineMatch {
    val match = OnlineMatch(
      game = game, playerID = me, services = services,
      isNewHere = isNewHere ?: (services.lastGame.code != game.code),
    ) ?: throw OnlineLobbyFailure.noSuchGame
    services.lastGame.code = game.code
    return match
  }

  private fun forget() {
    services.lastGame.code = null
  }

  private suspend fun currentPlayer(): String = services.player.signedIn() ?: throw OnlineLobbyFailure.noPlayer

}

/// The lobby the app made (`AppComposition`), for the views: the Swift's
/// `@Environment(OnlineLobby.self)`.
val LocalOnlineLobby = staticCompositionLocalOf<OnlineLobby> { error("No OnlineLobby was provided") }
