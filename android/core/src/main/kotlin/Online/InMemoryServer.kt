package com.owlorchard.hexchess

import kotlin.coroutines.resume
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine

/// The online server, kept in memory: for tests, UI tests and previews.
///
/// Plays by the Hex Chess server's rules (`Backend/cloudflare/src/games/match.ts`, `results.ts`):
/// it picks the codes, seats the maker as Black and the one who joins as White, takes a move only
/// from the side to move and only if it is legal, ends the game when the rules say, and works out
/// both ratings with `Elo`, from the ratings in the seats. A game against a guest is unrated for
/// both, and the same two players get three rated games at most. Random Match pairs the first two
/// to wait, the first as Black. A player may resign, or offer a draw the other accepts, declines
/// or moves on from, as on the server.
///
/// Every device asks through its own `session(for:)`, which knows who is asking, as the real
/// server knows from the sign-in. Watchers hear of a change after the request that made it, never
/// during it: on `scope`, the main thread's unless a test gives its own. Everything is asked on
/// that one thread, as the Swift's is on the main actor.
class InMemoryServer(
  private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main),
) {
  data class Player(
    val name: String,
    val country: String,
    /// Null for a guest.
    val elo: Int?,
    /// Their Game Center or Play Games photo, a JPEG.
    val photo: ByteArray?,
  ) {
    /// By what it holds, the photo's bytes too, as the Swift's is.
    override fun equals(other: Any?): Boolean =
      other is Player && name == other.name && country == other.country && elo == other.elo &&
        (photo?.contentEquals(other.photo) ?: (other.photo == null))

    override fun hashCode(): Int = listOf(name, country, elo, photo?.contentHashCode()).hashCode()
  }

  private val everyone = mutableMapOf<String, Player>()
  private val everyGame = mutableMapOf<String, OnlineGame>()
  private val everyReport = mutableMapOf<String, MutableMap<Side, String>>()

  val players: Map<String, Player> get() = everyone
  val games: Map<String, OnlineGame> get() = everyGame

  /// The ends each player said they saw, by code and side.
  val reports: Map<String, Map<Side, String>> get() = everyReport

  /// Codes handed out, in order. Random ones once it runs out.
  var codes: List<String> = emptyList()

  private val boards = mutableMapOf<String, Game>()
  private val watchers = LinkedHashMap<Long, Pair<String, (OnlineGame) -> Unit>>()
  private var watches = 0L
  private val queue = mutableListOf<Waiting>()

  private class Waiting(val playerID: String, val found: CancellableContinuation<String>)

  /// Rated games between the same two players, by the pair.
  private val ratedGames = mutableMapOf<String, Int>()

  // ANDROID: no `liveActivities`, nor `followLiveActivity`: the Lock Screen's Live Activity is an
  // iPhone's.

  /// How many moves had been played when each player last offered a draw, by code and side.
  private val drawsOffered = mutableMapOf<String, MutableMap<Side, Int>>()

  /// For UI tests, which have one device: this player joins every game made, a moment later,
  /// never moves, and accepts any draw offered them.
  var standIn: String? = null

  /// What a device talks to: this server, as `player` (their id, and whether they are a guest:
  /// `id to isGuest`, where the Swift has a tuple).
  fun session(`for`: () -> Pair<String, Boolean>?): InMemorySession = InMemorySession(server = this, player = `for`)

  // MARK: - Arranging a test

  fun putPlayer(id: String, name: String = "", country: String = "", elo: Int? = Elo.start, photo: ByteArray? = null) {
    everyone[id] = Player(name = name, country = country, elo = elo, photo = photo)
  }

  val waitingInQueue: List<String> get() = queue.map { it.playerID }

  /// A game that is no longer there, as after 90 days without a move.
  fun removeGame(code: String) {
    everyGame.remove(code)
    boards.remove(code)
  }

  // MARK: - Games

  fun create(by: String, white: String? = null, random: Boolean = false): OnlineGame {
    var code = if (codes.isEmpty()) newCode() else codes.first().also { codes = codes.drop(1) }
    while (code in everyGame) code = newCode()
    var game = OnlineGame(
      code = code, status = OnlineGame.Status.waiting, black = seat(by), white = null, moves = emptyList(), end = null,
      rated = null, ratings = null, isRandomMatch = random,
    )
    if (white != null) game = game.copy(white = seat(white), status = OnlineGame.Status.playing)
    boards[code] = Game(variant)
    save(game)
    val standIn = standIn
    if (standIn != null && standIn != by && white == null) {
      scope.launch { runCatching { join(code, by = standIn) } }
    }
    return game
  }

  fun join(code: String, by: String): OnlineGame {
    val game = everyGame[code] ?: throw OnlineLobbyFailure.noSuchGame
    if (game.side(of = by) != null) return game
    if (game.status != OnlineGame.Status.waiting) throw OnlineLobbyFailure.gameIsFull
    val joined = game.copy(white = seat(by), black = seat(game.black.id), status = OnlineGame.Status.playing)
    save(joined)
    return joined
  }

  /// Plays `move` as the `ply`th; the same move again is harmless. Throws what the server
  /// refuses with.
  fun play(move: Move, ply: Int, `in`: String, by: String) {
    val code = `in`
    var game = everyGame[code] ?: throw Refused.notFound
    val board = boards[code] ?: throw Refused.notFound
    val side = game.side(of = by) ?: throw Refused.reason("notYourGame")
    if (ply < game.moves.size) {
      if (game.moves[ply] != move) throw Refused.reason("ply")
      return
    }
    if (game.status != OnlineGame.Status.playing) throw Refused.reason("notPlaying")
    if (ply != game.moves.size) throw Refused.reason("ply")
    if (side != board.sideToMove) throw Refused.reason("notYourTurn")
    val after = try { board.playing(move).game } catch (_: Exception) { throw Refused.reason("illegal") }
    boards[code] = after
    game = game.copy(moves = game.moves + move)
    // Moving on is how a player says no to a draw without saying it.
    if (game.drawOffer == side.opponent) game = game.copy(drawOffer = null)
    after.outcome?.let { game = finish(game, it) }
    save(game)
  }

  /// `player` gives the game up, whoever's turn it is; again is harmless.
  fun resign(code: String, by: String) {
    val game = everyGame[code] ?: throw Refused.notFound
    val side = game.side(of = by) ?: throw Refused.reason("notYourGame")
    val outcome = Outcome.resignation(winner = side.opponent)
    if (game.end?.madeByPlayers == outcome) return
    if (game.status != OnlineGame.Status.playing) throw Refused.reason("notPlaying")
    save(finish(game, outcome))
  }

  /// `player` offers a draw, or accepts or declines the other's. An offer stands until the other
  /// answers it or moves; offering while the other's stands accepts it.
  fun draw(action: DrawAction, `in`: String, by: String) {
    val code = `in`
    var game = everyGame[code] ?: throw Refused.notFound
    val side = game.side(of = by) ?: throw Refused.reason("notYourGame")
    // A retry of the offer or acceptance that agreed it.
    if (game.end?.madeByPlayers == Outcome.agreement && action != DrawAction.decline) return
    if (game.status != OnlineGame.Status.playing) throw Refused.reason("notPlaying")
    val isTheirs = game.drawOffer == side.opponent
    when {
      action == DrawAction.decline -> {
        if (!isTheirs) return
        game = game.copy(drawOffer = null)
      }
      action == DrawAction.offer && !isTheirs -> {
        if (game.drawOffer == side) return
        val last = drawsOffered[code]?.get(side)
        if (last != null && game.moves.size < last + OnlineGame.movesBetweenDrawOffers) throw Refused.reason("tooSoon")
        game = game.copy(drawOffer = side)
        drawsOffered.getOrPut(code) { mutableMapOf() }[side] = game.moves.size
        val standIn = standIn
        if (standIn != null && game.opponent(of = by)?.id == standIn) {
          scope.launch { runCatching { draw(DrawAction.accept, `in` = code, by = standIn) } }
        }
      }
      else -> {
        if (!isTheirs) throw Refused.reason("noOffer")
        game = finish(game, Outcome.agreement)
      }
    }
    save(game)
  }

  /// The end `player` saw, as the server takes it in shadow mode (`docs/CLOUDFLARE_PLAN.md` §5):
  /// one the server's game does not have yet ends it, disputed and unrated, and one that differs
  /// from the server's end takes the ratings back.
  fun report(outcome: Outcome, ply: Int, `in`: String, by: String) {
    val code = `in`
    var game = everyGame[code] ?: throw Refused.notFound
    // A resignation or an agreed draw is the server's to say.
    val side = game.side(of = by) ?: return
    if (!outcome.isOnTheBoard) return
    everyReport.getOrPut(code) { mutableMapOf() }[side] = outcome.wireName
    when (game.status) {
      OnlineGame.Status.waiting -> return
      OnlineGame.Status.playing -> game = finish(game, null)
      OnlineGame.Status.over -> {
        // Only an end the board gave is one an app's rules may see differently.
        val end = game.end ?: return
        if (end.kind !in boardKinds) return
        val ours = end.winner?.let { "${end.kind} ${it.wireName}" } ?: end.kind
        if (ours == outcome.wireName && ply == end.ply) return
        game = takeBackRatings(game)
      }
    }
    save(game)
  }

  fun leave(code: String, by: String) {
    val game = everyGame[code] ?: return
    if (game.black.id != by || game.status != OnlineGame.Status.waiting) return
    everyGame.remove(code)
    boards.remove(code)
  }

  fun watch(code: String, onChange: (OnlineGame) -> Unit): OnlineWatch {
    val id = watches++
    watchers[id] = code to onChange
    scope.launch {
      val game = everyGame[code]
      if (game != null && id in watchers) onChange(game)
    }
    return InMemoryWatch { watchers.remove(id) }
  }

  // MARK: - Random Match

  suspend fun findMatch(by: String): String = suspendCancellableCoroutine { found ->
    val partner = queue.indexOfFirst { it.playerID != by }
    if (partner >= 0) {
      val black = queue.removeAt(partner)
      val game = create(by = black.playerID, white = by, random = true)
      black.found.resume(game.code)
      found.resume(game.code)
    } else {
      val waiting = Waiting(playerID = by, found = found)
      queue.add(waiting)
      // Given up: out of the queue.
      found.invokeOnCancellation { queue.remove(waiting) }
    }
  }

  // MARK: - Players

  fun profile(of: String): PlayerProfile? =
    everyone[of]?.let { PlayerProfile(name = it.name, country = it.country, photo = it.photo?.let(PlayerPhoto::jpeg)) }

  fun leaderboard(limit: Int): List<LeaderboardEntry> =
    everyone.mapNotNull { (id, player) ->
      player.elo?.let {
        LeaderboardEntry(
          id = id, name = player.name.ifEmpty { "Player" }, country = player.country, elo = it,
          photo = player.photo?.let(PlayerPhoto::jpeg),
        )
      }
    }
      .sortedWith(compareByDescending<LeaderboardEntry> { it.elo }.thenBy { it.id })
      .take(limit)

  /// A device says who it is: a player the server has not seen is added, and one who has signed
  /// in since or out loses or gains the guest's want of a rating.
  fun meet(id: String, isGuest: Boolean) {
    val player = everyone[id] ?: return putPlayer(id, elo = if (isGuest) null else Elo.start)
    everyone[id] = when {
      isGuest -> player.copy(elo = null)
      player.elo == null -> player.copy(elo = Elo.start)
      else -> player
    }
  }

  // MARK: - Behind the requests

  private fun seat(id: String): OnlineGame.Seat {
    val player = everyone[id]
    return OnlineGame.Seat(
      id = id, name = player?.name ?: "", country = player?.country ?: "",
      avatar = if (player?.photo == null) null else "1", rating = player?.elo,
    )
  }

  /// The game ended, and both ratings changed if it counts. With no outcome it is disputed: an
  /// app saw an end the server's game does not have.
  private fun finish(playing: OnlineGame, outcome: Outcome?): OnlineGame {
    val game = playing.copy(
      status = OnlineGame.Status.over,
      end = OnlineGame.End(kind = outcome?.let(::kind) ?: "disputed", winner = outcome?.winner, ply = playing.moves.size),
      drawOffer = null,
      rated = false,
    )
    val white = game.white
    val blackBefore = game.black.rating
    val whiteBefore = white?.rating
    if (outcome == null || white == null || blackBefore == null || whiteBefore == null) return game
    val pair = listOf(game.black.id, white.id).sorted().joinToString("|")
    val counted = ratedGames[pair] ?: 0
    if (counted >= ratedGamesPerPair) return game
    ratedGames[pair] = counted + 1
    val blackAfter = Elo.rating(blackBefore, against = whiteBefore, scoring = variant.score(Side.black, outcome))
    val whiteAfter = Elo.rating(whiteBefore, against = blackBefore, scoring = variant.score(Side.white, outcome))
    // Each change is added to the rating as it is now, so two games at once both count.
    change(game.black.id, by = blackAfter - blackBefore)
    change(white.id, by = whiteAfter - whiteBefore)
    return game.copy(
      rated = true,
      ratings = OnlineGame.Ratings(
        black = OnlineGame.Ratings.Change(before = blackBefore, after = blackAfter),
        white = OnlineGame.Ratings.Change(before = whiteBefore, after = whiteAfter),
      ),
    )
  }

  private fun takeBackRatings(game: OnlineGame): OnlineGame {
    val ratings = game.ratings
    val white = game.white
    if (game.rated != true || ratings == null || white == null) return game
    change(game.black.id, by = -(ratings.black.after - ratings.black.before))
    change(white.id, by = -(ratings.white.after - ratings.white.before))
    return game.copy(rated = false, ratings = null)
  }

  /// A rated player's rating, moved by that much.
  private fun change(id: String, by: Int) {
    val player = everyone[id] ?: return
    val elo = player.elo ?: return
    everyone[id] = player.copy(elo = elo + by)
  }

  private fun save(game: OnlineGame) {
    everyGame[game.code] = game
    for ((id, watcher) in watchers.toList()) {
      if (watcher.first != game.code) continue
      scope.launch {
        val latest = everyGame[game.code]
        if (latest != null && id in watchers) watcher.second(latest)
      }
    }
  }

  /// What the server says no with.
  sealed class Refused : Exception() {
    data object notFound : Refused()
    data class reason(val reason: String) : Refused()
  }

  companion object {
    /// The same two players' rated games, as a day's limit (`docs/CLOUDFLARE_PLAN.md`, decision C10).
    const val ratedGamesPerPair = 3

    // ANDROID: `OnlineMatch.variant` in the Swift, the app's: the same one here.
    /// Only Gliński's game is played online.
    private val variant get() = Variant.glinski

    /// An end's kind, the first word of how it is written: "checkmate", "quietMoveLimit".
    private fun kind(of: Outcome): String = of.wireName.substringBefore(" ")

    private val boardKinds = setOf("checkmate", "stalemate", "quietMoveLimit", "repetition")

    /// Six capital letters, as the server makes them.
    fun newCode(): String = (0..<6).map { "ABCDEFGHIJKLMNOPQRSTUVWXYZ".random() }.joinToString("")
  }
}

private class InMemoryWatch(private var stop: (() -> Unit)?) : OnlineWatch {
  override fun cancel() {
    stop?.invoke()
    stop = null
  }
}
