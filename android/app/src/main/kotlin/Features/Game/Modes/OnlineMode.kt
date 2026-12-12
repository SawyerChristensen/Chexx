package com.owlorchard.hexchess

/// Someone here against someone on another device. The board faces the side played here, and the
/// other side's moves come from the server, through the match.
class OnlineMode(val match: OnlineMatch) : GameMode {
  override val players: Players =
    if (match.side == Side.white) {
      Players(white = Players.Player.person, black = Players.Player.remote)
    } else {
      Players(white = Players.Player.remote, black = Players.Player.person)
    }

  /// The server keeps the game, not this device.
  override val saveSlot: SaveSlot? = null
  override val savedOpponent: SavedGame.Opponent = SavedGame.Opponent.passAndPlay

  override fun orientation(game: Game): Side = match.side

  override suspend fun opponentMove(game: Game): Move? = match.move(after = game.moves)

  override fun stop() {
    match.leave()
  }

  /// Nothing to stop: the match still sends the last move and the end seen here, and hears
  /// the server's end and ratings, which the game-over window shows. It leaves with the screen.
  override fun gameEnded() {}

  // MARK: Resigning, and agreeing a draw: the server's to settle, through the match

  override val actions: List<GameAction> = listOf(GameAction.resign, GameAction.offerDraw)
  override val canResign: Boolean get() = match.isBeingPlayed && !match.isResigning

  override fun resign() {
    match.resign()
  }

  override val canOfferDraw: Boolean get() = match.canOfferDraw
  override val drawOffer: DrawOffer? get() = match.drawOffer

  override fun offerDraw() {
    match.offerDraw()
  }

  override fun answerDraw(accepting: Boolean) {
    match.answerDraw(accepting = accepting)
  }

  override suspend fun ending(after: Game): Outcome? = match.ending(after = after.moves)
}
