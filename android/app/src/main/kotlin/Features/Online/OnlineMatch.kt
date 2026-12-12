package com.owlorchard.hexchess

import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/// One online game as this device plays it: the side played here, the opponent, and the game as
/// the server last showed it.
///
/// `OnlineMode` waits on it for the opponent's moves and `OnlineReaction` hands it this device's,
/// so the game screen knows nothing of the server. The server referees: it plays the opponent's
/// moves to this device as it played them, and works out both ratings when the game ends. A
/// resignation, and a draw offered and agreed, go to the server too, and the game ends when it
/// says so (`ending(after:)`), for the player who resigned as for the other.
///
/// Main thread only, as the Swift's is `@MainActor`; what a view reads is snapshot state. Made
/// with `OnlineMatch(game = …, playerID = …, services = …)`, which is nil where the Swift's
/// failable `init?` is. Two matches are equal only if they are the same one.
///
/// ANDROID: there is no Live Activity: `liveActivity`, `liveGame(_:)` and `followLiveActivity`
/// are left out, and `Services` has no `liveActivity`.
class OnlineMatch private constructor(
  private var game: OnlineGame,
  private val playerID: String,
  private val services: Services,
  /// The side played on this device.
  val side: Side,
  isNewHere: Boolean,
) {
  val code: String = game.code

  /// Made by Random Match, between strangers, whose photos are not shown.
  val isRandomMatch: Boolean = game.isRandomMatch

  /// The moves on the server when the match was found. A resumed game starts from them.
  val startingMoves: List<Move> = game.moves.toList()

  /// How the game had ended when the match was found, if its players ended it and this device
  /// has shown that end before: the board then opens on a game that is over, and nothing is
  /// celebrated or counted a second time.
  val startingEnd: Outcome? =
    if (isNewHere && game.status == OnlineGame.Status.over) game.end?.madeByPlayers else null

  /// Nil until someone takes the other seat.
  var opponentID: String? by mutableStateOf(game.opponent(of = playerID)?.id)
    private set

  /// Nil until the opponent's profile has been looked for. Without a name when there is none.
  var opponent: PlayerProfile? by mutableStateOf(null)
    private set

  /// The opponent's rating as the game began; nil for a guest, and until someone joins.
  var opponentRating: Int? by mutableStateOf(game.opponent(of = playerID)?.rating)
    private set

  /// What the game did to this player's rating, once the server has said.
  var rating: RatingChange by mutableStateOf(RatingChange.unknown)
    private set

  /// Someone has joined, and the server's game goes on: it may be resigned.
  var isBeingPlayed: Boolean by mutableStateOf(false)
    private set

  /// The draw offered and not yet answered, if there is one.
  var drawOffer: DrawOffer? by mutableStateOf(null)
    private set

  /// This player may offer a draw: someone has joined, the game goes on, no offer stands, and
  /// their last was a move each ago.
  var canOfferDraw: Boolean by mutableStateOf(false)
    private set

  /// This player has resigned, and the server has yet to say the game is over.
  var isResigning: Boolean by mutableStateOf(false)
    private set

  sealed class RatingChange {
    /// Not ended, or a game that did not count: against a guest, or past the day's limit.
    data object unknown : RatingChange()

    /// Guests have no rating.
    data object guest : RatingChange()

    data class changed(val from: Int, val to: Int) : RatingChange()
  }

  private var watch: OnlineWatch? = null
  private val listeners = mutableMapOf<Any, Channel<OnlineGame>>()

  /// The moves and the end report made here, sent one after another, in order.
  private var outbox: Job? = null
  private var isLeft = false

  /// How many moves the server had when this player last offered a draw from this device.
  private var offeredDrawAt: Int? = null

  /// What a match talks to.
  data class Services(
    val server: OnlineServer,
    val player: OnlinePlayer,
    val achievements: AchievementService,
    val lastGame: LastOnlineGame,
  )

  init {
    showDrawOffer()
  }

  /// The game the board opens on: the server's moves, played on trust, since the opponent may be
  /// on 1.x, which only refuses a move from the wrong side, as no real game has.
  val startingGame: Game
    get() {
      val game = try {
        Game(variant, trusting = startingMoves)
      } catch (_: Exception) {
        Game(variant)
      }
      return startingEnd?.let { game.ended(it)?.game } ?: game
    }

  // MARK: - Playing

  /// Starts listening to the server. Called once, when the game screen opens.
  fun begin() {
    if (watch != null || isLeft) return
    watch = services.server.watch(code) { received(it) }
    opponentID?.let { loadOpponent(it) }
    if (game.status == OnlineGame.Status.over) showRating(game)
  }

  /// The move after `after`, once the server has it. Nil if the match is left first.
  suspend fun move(after: List<Move>): Move? {
    val moves = after.toList()
    return firstUpdate { game ->
      if (game.moves.size > moves.size && game.moves.subList(0, moves.size) == moves) game.moves[moves.size] else null
    }
  }

  /// Sends the move made here, the `ply`th of the game.
  fun send(move: Move, ply: Int) {
    enqueue { server, code -> server.send(move, ply = ply, to = code) }
  }

  /// The game is over on this device's board: the server hears what it saw, after the last
  /// move, and answers with the ratings. An end the players made, a resignation or an agreed
  /// draw, came from the server, which needs no telling.
  fun finish(outcome: Outcome, game: Game) {
    services.lastGame.code = null
    if (!outcome.isOnTheBoard) return
    val ply = game.moves.size
    enqueue { server, code -> server.report(outcome, ply = ply, to = code) }
  }

  // MARK: - Resigning, and agreeing a draw

  /// Gives the game up. It ends once the server says so.
  fun resign() {
    if (!isBeingPlayed || isResigning) return
    isResigning = true
    enqueue(refused = { isResigning = false }) { server, code -> server.resign(code) }
  }

  /// Offers the opponent a draw, which stands until they answer or move.
  fun offerDraw() {
    if (!canOfferDraw) return
    offeredDrawAt = game.moves.size
    // Shown at once; the server's word, when it comes, is the one that counts.
    game = game.copy(drawOffer = side)
    showDrawOffer()
    enqueue(refused = { putAwayDrawOffer(by = side) }) { server, code -> server.draw(DrawAction.offer, code) }
  }

  /// Accepts or declines the draw the opponent offered. Accepted, the game ends once the server
  /// says so.
  fun answerDraw(accepting: Boolean) {
    if (drawOffer != DrawOffer.theirs) return
    putAwayDrawOffer(by = side.opponent)
    enqueue { server, code -> server.draw(if (accepting) DrawAction.accept else DrawAction.decline, code) }
  }

  /// How the game ended, once the server says its players ended it: one resigned, or they agreed
  /// a draw. Not before `after` are all of the game the server has, so that the board has the
  /// last move first. Nil if the match is left first.
  suspend fun ending(after: List<Move>): Outcome? {
    val moves = after.toList()
    return firstUpdate { game ->
      if (game.status == OnlineGame.Status.over && game.moves.size <= moves.size) game.end?.madeByPlayers else null
    }
  }

  private fun putAwayDrawOffer(by: Side?) {
    if (game.drawOffer == by) game = game.copy(drawOffer = null)
    showDrawOffer()
  }

  private fun showDrawOffer() {
    isBeingPlayed = game.status == OnlineGame.Status.playing && game.white != null
    drawOffer = if (isBeingPlayed) game.drawOffer?.let { if (it == side) DrawOffer.ours else DrawOffer.theirs } else null
    val isTooSoon = offeredDrawAt?.let { game.moves.size < it + OnlineGame.movesBetweenDrawOffers } ?: false
    canOfferDraw = isBeingPlayed && game.drawOffer == null && !isTooSoon
  }

  /// The game screen is closing. A game nobody joined is left on the server too, so no one can
  /// join it later.
  fun leave() {
    isLeft = true
    watch?.cancel()
    watch = null
    val waiting = listeners.values.toList()
    listeners.clear()
    for (listener in waiting) listener.close()
    if (opponentID != null) return
    services.lastGame.code = null
    val server = services.server
    val code = code
    Platform.scope.launch {
      try {
        server.leave(code)
      } catch (_: Exception) {
      }
    }
  }

  // MARK: - What the server says

  private fun received(newer: OnlineGame) {
    game = newer
    val opponent = newer.opponent(of = playerID)
    if (opponentID == null && opponent != null) {
      opponentID = opponent.id
      opponentRating = opponent.rating
      // Someone joined while this device waited.
      services.achievements.unlock(AchievementID.friendlyHexchange)
      loadOpponent(opponent.id)
    }
    if (newer.status == OnlineGame.Status.over) {
      showRating(newer)
      isResigning = false
    }
    showDrawOffer()
    for (listener in listeners.values.toList()) listener.trySend(newer)
  }

  /// The game as it stands, then each change, until `pick` takes something from one: only the
  /// newest matters. Nil once the match is left. The Swift's `for await game in updates()`.
  private suspend fun <T : Any> firstUpdate(pick: (OnlineGame) -> T?): T? {
    val updates = Channel<OnlineGame>(Channel.CONFLATED)
    val id = Any()
    if (isLeft) return null
    listeners[id] = updates
    updates.trySend(game)
    try {
      for (game in updates) pick(game)?.let { return it }
      return null
    } finally {
      listeners.remove(id)
    }
  }

  private fun loadOpponent(id: String) {
    Platform.scope.launch {
      val seat = game.opponent(of = playerID)
      val profile = try {
        services.server.profile(of = id)
      } catch (error: CancellationException) {
        throw error
      } catch (_: Exception) {
        null
      }
      opponent = profile ?: PlayerProfile(name = seat?.name, country = seat?.country ?: "")
      // ANDROID: the Swift starts the Lock Screen's Live Activity here, which Android has none of.
    }
  }

  /// The server worked out both ratings when the game ended (`docs/CLOUDFLARE_PLAN.md` §5.1).
  /// A second `over` that says the game did not count after all (an app said, after the end,
  /// that it saw another end) takes the change back, as the server does; the server's own
  /// figure comes with the next sign-in.
  private fun showRating(game: OnlineGame) {
    if (services.player.isGuest) {
      rating = RatingChange.guest
      return
    }
    val change = if (game.rated == true) game.ratings?.get(side) else null
    if (change == null) {
      val shown = rating
      if (game.rated == false && shown is RatingChange.changed) {
        services.player.ratingChanged(to = shown.from)
        rating = RatingChange.unknown
      }
      return
    }
    val changed = RatingChange.changed(from = change.before, to = change.after)
    if (rating == changed) return
    services.player.ratingChanged(to = change.after)
    rating = changed
  }

  /// Runs `request` after everything sent before it, trying again while the server cannot be
  /// reached, until it is through or turned down, when `refused` runs. A move made just before
  /// the screen closed still goes: once the match is left, it gives up only after half a minute
  /// of tries.
  private fun enqueue(refused: (() -> Unit)? = null, request: suspend (OnlineServer, String) -> Unit) {
    val before = outbox
    val server = services.server
    val code = code
    outbox = Platform.scope.launch {
      before?.join()
      var pause = 1.0
      var attempt = 1
      while (true) {
        try {
          request(server, code)
          return@launch
        } catch (error: CancellationException) {
          throw error
        } catch (error: Exception) {
          if (error != ServerError.unreachable) {
            Log.w("OnlineMatch", "The server turned down a move or report: $error")
            refused?.invoke()
            return@launch
          }
          if (attempt >= triesAfterLeaving && isLeft) return@launch
          delay((pause * 1000).toLong())
          pause = minOf(pause * 2, 15.0)
        }
        attempt += 1
      }
    }
  }

  companion object {
    /// Only Gliński's game is played online.
    val variant: Variant get() = Variant.glinski

    /// 1, 2, 4, 8 and 15 seconds apart.
    private const val triesAfterLeaving = 6

    /// Nil if `playerID` has no seat in `game`.
    ///
    /// - Parameter isNewHere: this is not the game this device was last in. If its players have
    ///   ended it, a resignation or a draw agreed, this device was told at the time, or was never
    ///   in it: the end is shown and not told again (`startingEnd`).
    operator fun invoke(game: OnlineGame, playerID: String, services: Services, isNewHere: Boolean = false): OnlineMatch? {
      val side = game.side(of = playerID) ?: return null
      return OnlineMatch(game = game, playerID = playerID, services = services, side = side, isNewHere = isNewHere)
    }
  }
}

/// The line the game-over window shows under the result. Empty while unknown.
val OnlineMatch.RatingChange.text: String
  get() = when (this) {
    OnlineMatch.RatingChange.unknown -> ""
    // Shown instead of an ELO change when the local player is signed in anonymously (guest).
    OnlineMatch.RatingChange.guest -> L("Sign in to track your ELO rating")
    // Your ELO rating changed from {oldElo} to {newElo} ({+/- difference}).
    is OnlineMatch.RatingChange.changed -> {
      val difference = to - from
      L(
        "Your ELO rating changed from %d to %d (%@)",
        PlainNumber(from), PlainNumber(to), if (difference >= 0) "+$difference" else "$difference",
      )
    }
  }

/// A whole number written as it is, "1200", as the Swift's `String(format:)` writes a `%d`: `L`
/// writes one as the phone's language groups it, "1,200", which a rating is never written as. `L`
/// falls back on the argument's own words where it cannot be made a `Long`.
private class PlainNumber(private val value: Int) : Number() {
  override fun toLong(): Long = throw NumberFormatException()
  override fun toInt(): Int = value
  override fun toDouble(): Double = value.toDouble()
  override fun toFloat(): Float = value.toFloat()
  override fun toShort(): Short = value.toShort()
  override fun toByte(): Byte = value.toByte()
  override fun toString(): String = value.toString()
}

/// Their name, or "Unknown Player".
val PlayerProfile.displayName: String get() = name ?: L("Unknown Player")
