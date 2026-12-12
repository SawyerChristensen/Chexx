package com.owlorchard.hexchess

import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ensureActive

/// The live `OnlineServer`: the Hex Chess server, through `HexChessAPI` (`docs/CLOUDFLARE_PLAN.md`
/// §4). Requests go over HTTPS; an open game listens on its own socket (`GameSocket`), and Random
/// Match waits on one.
class WorkerServer(private val api: HexChessAPI) : OnlineServer {
  // MARK: - Games

  override suspend fun game(code: String): OnlineGame? = api.find("games/$code")

  override suspend fun create(): OnlineGame = api.send("POST", "games", json = EmptyRequest())

  override suspend fun join(code: String): OnlineGame =
    try {
      api.send("POST", "games/$code/join", json = EmptyRequest())
    } catch (error: ServerError.refused) {
      throw when (error.status) {
        404 -> OnlineLobbyFailure.noSuchGame
        409 -> OnlineLobbyFailure.gameIsFull
        else -> error
      }
    }

  override suspend fun send(move: Move, ply: Int, to: String) {
    val request = MoveRequest(ply = ply, move = OnlineMoves.pair(move))
    api.send<MoveRequest, OnlineGame>("POST", "games/$to/moves", json = request)
  }

  override suspend fun report(outcome: Outcome, ply: Int, to: String) {
    api.send<EndReport, Unit>("POST", "games/$to/end", json = EndReport(ply = ply, outcome = outcome.wireName))
  }

  override suspend fun resign(code: String) {
    api.send<EmptyRequest, OnlineGame>("POST", "games/$code/resign", json = EmptyRequest())
  }

  override suspend fun draw(action: DrawAction, `in`: String) {
    api.send<DrawRequest, OnlineGame>("POST", "games/${`in`}/draw", json = DrawRequest(action = action.rawValue))
  }

  override suspend fun leave(code: String) {
    try {
      api.send("DELETE", "games/$code")
    } catch (error: ServerError.refused) {
      // Someone joined after all, or it is gone already: nothing to leave.
      if (error.status != 409 && error.status != 404) throw error
    }
  }

  override fun watch(code: String, onChange: (OnlineGame) -> Unit): OnlineWatch =
    GameSocket(api = api, code = code, onChange = onChange)

  // MARK: - Random Match

  override suspend fun findMatch(): String {
    val socket = api.socket("queue/socket")
    val life = SocketLife()
    val keepingAlive = GameSocket.keepAlive(socket, life, api.scope)
    try {
      while (true) {
        val text = try {
          socket.receive()
        } catch (error: Exception) {
          // Given up: the server hears that this player has gone away.
          if (error is CancellationException) socket.cancel(code = 1001)
          coroutineContext.ensureActive()
          if (socket.refusedStatus == 401) api.sessionRefused()
          throw ServerError.unreachable
        }
        life.heard()
        val frame = try { HexChessAPI.json.decodeFromString(QueueFrame.serializer(), text) } catch (_: Exception) { continue }
        val code = frame.code
        if (frame.t == "matched" && code != null) return code
      }
    } finally {
      keepingAlive.cancel()
      socket.cancel(code = 1000)
    }
  }

  // MARK: - Players

  override suspend fun profile(of: String): PlayerProfile? {
    val player = api.find<PublicPlayer>("players/$of") ?: return null
    return PlayerProfile(
      name = player.name, country = player.country ?: "",
      photo = photo(of = player.id, avatar = player.avatar, photoURL = player.photoURL),
    )
  }

  override suspend fun leaderboard(limit: Int): List<LeaderboardEntry> {
    val answer: LeaderboardAnswer = api.get("leaderboard?limit=$limit")
    return answer.rows.map { row ->
      LeaderboardEntry(
        id = row.id, name = row.name ?: "Player", country = row.country ?: "", elo = row.elo,
        photo = photo(of = row.id, avatar = row.avatar, photoURL = row.photoURL),
      )
    }
  }

  /// The Google account's picture, or else the Game Center or Play Games photo on the server:
  /// the order the player sees their own in (`Account.picture`).
  private fun photo(of: String, avatar: String?, photoURL: String?): PlayerPhoto? {
    if (!photoURL.isNullOrEmpty()) return PlayerPhoto.url(photoURL)
    return avatar?.let { PlayerPhoto.url(api.avatarURL(of = of, version = it)) }
  }
}
