package com.owlorchard.hexchess

import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow

/// The server online games are played through, no wider than they need it
/// (`docs/CLOUDFLARE_PLAN.md` §7.3). It knows who is asking, picks the codes, referees the moves
/// and works out the ratings.
///
/// Live, it is the Hex Chess server (`WorkerServer`). In tests, UI tests and previews it is
/// `InMemoryServer`, which plays by the same rules in memory, so everything above this interface
/// runs without a network.
interface OnlineServer {
  // MARK: Games

  /// Null if there is no such game.
  suspend fun game(code: String): OnlineGame?

  /// A new game with a code the server picks, the player asking in Black's seat.
  suspend fun create(): OnlineGame

  /// Takes White's seat; or, for a player already seated, the game as it stands. Throws
  /// `OnlineLobbyFailure.noSuchGame` or `.gameIsFull`.
  suspend fun join(code: String): OnlineGame

  /// One move, the `ply`th of the game, counted from 0. Sending one twice is harmless.
  suspend fun send(move: Move, ply: Int, to: String)

  /// The end this device saw, after `ply` moves: the server checks it against its own.
  suspend fun report(outcome: Outcome, ply: Int, to: String)

  /// Gives the game up: it ends, won by the other player. Again is harmless.
  suspend fun resign(code: String)

  /// Offers a draw, or accepts or declines the one the other player offered. Throws if the
  /// server turns it down: no offer to accept, or an offer too soon after the last.
  suspend fun draw(action: DrawAction, `in`: String)

  /// Leaves a game nobody joined, so that no one can join it later. A game under way stays.
  suspend fun leave(code: String)

  // ANDROID: no `followLiveActivity(at:opponentName:in:)`: the Lock Screen's Live Activity is an
  // iPhone's.

  /// Calls `onChange` with the game soon after it is called, then after every change, until the
  /// watch is cancelled.
  fun watch(code: String, onChange: (OnlineGame) -> Unit): OnlineWatch

  // MARK: Random Match

  /// Waits until the server pairs the player with someone, and gives the code of their game.
  /// Cancelling the coroutine leaves the queue.
  suspend fun findMatch(): String

  // MARK: Players

  /// Null if there is no such player.
  suspend fun profile(of: String): PlayerProfile?

  /// The highest-rated players, best first.
  suspend fun leaderboard(limit: Int): List<LeaderboardEntry>
}

/// `watch` as a `Flow`: the game soon after it is collected, then after every change, until the
/// collector leaves.
fun OnlineServer.changes(code: String): Flow<OnlineGame> = callbackFlow {
  val watch = watch(code) { trySend(it) }
  awaitClose { watch.cancel() }
}

/// Something the server keeps telling us about until it is cancelled.
interface OnlineWatch {
  fun cancel()
}

// ANDROID: `OnlineLobby.Failure` in the Swift. The lobby is the app's (it holds what the screen
// shows) and the servers here throw these, so they are named here.
/// Why a game could not be made, joined or found.
sealed class OnlineLobbyFailure : Exception() {
  /// Nobody is signed in, not even as a guest: there is no network.
  data object noPlayer : OnlineLobbyFailure()

  /// No game has that code.
  data object noSuchGame : OnlineLobbyFailure()

  /// Someone else has already joined it.
  data object gameIsFull : OnlineLobbyFailure()
}

/// A player's photo: the server's link to it, or, in memory, the JPEG itself.
sealed interface PlayerPhoto {
  data class url(val url: String) : PlayerPhoto

  class jpeg(val data: ByteArray) : PlayerPhoto {
    override fun equals(other: Any?): Boolean = other is jpeg && data.contentEquals(other.data)
    override fun hashCode(): Int = data.contentHashCode()
    override fun toString(): String = "jpeg(${data.size} bytes)"
  }
}

/// Another player as the game screen shows them.
data class PlayerProfile(
  val name: String? = null,
  /// A region code such as "NZ", or empty.
  val country: String = "",
  /// Their Google picture, or their Game Center or Play Games photo; null for neither.
  val photo: PlayerPhoto? = null,
)

/// One row of the leaderboard.
data class LeaderboardEntry(
  /// The player's id.
  val id: String,
  val name: String,
  val country: String,
  val elo: Int,
  /// Their Google picture, or their Game Center photo (Play Games on Android); null for neither.
  val photo: PlayerPhoto?,
)
