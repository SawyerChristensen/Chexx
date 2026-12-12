package com.owlorchard.hexchess

/// One device's way to the in-memory server: the server's requests, as the player it was made for.
class InMemorySession(
  val server: InMemoryServer,
  /// Who is asking: their id, and whether they are a guest. Null for nobody.
  private val player: () -> Pair<String, Boolean>?,
) : OnlineServer {
  private fun me(): String {
    val (id, isGuest) = player() ?: throw OnlineLobbyFailure.noPlayer
    server.meet(id, isGuest = isGuest)
    return id
  }

  override suspend fun game(code: String): OnlineGame? = server.games[code]

  override suspend fun create(): OnlineGame = server.create(by = me())

  override suspend fun join(code: String): OnlineGame = server.join(code, by = me())

  override suspend fun send(move: Move, ply: Int, to: String) = server.play(move, ply = ply, `in` = to, by = me())

  override suspend fun report(outcome: Outcome, ply: Int, to: String) = server.report(outcome, ply = ply, `in` = to, by = me())

  override suspend fun resign(code: String) = server.resign(code, by = me())

  override suspend fun draw(action: DrawAction, `in`: String) = server.draw(action, `in` = `in`, by = me())

  override suspend fun leave(code: String) = server.leave(code, by = me())

  override fun watch(code: String, onChange: (OnlineGame) -> Unit): OnlineWatch = server.watch(code, onChange = onChange)

  override suspend fun findMatch(): String = server.findMatch(by = me())

  override suspend fun profile(of: String): PlayerProfile? = server.profile(of = of)

  override suspend fun leaderboard(limit: Int): List<LeaderboardEntry> = server.leaderboard(limit = limit)
}
