package com.owlorchard.hexchess

/// Sends each move made here to the server, and, when the game ends, the end this device saw,
/// which the server checks against its own before it changes the ratings.
class OnlineReaction(val match: OnlineMatch, val players: Players) : GameReaction {
  override fun handle(event: GameEvent, game: Game) {
    when (event) {
      is GameEvent.moved -> {
        // The opponent's moves came from the server; only ours go to it.
        val record = event.record
        if (players[record.piece.side] == Players.Player.person) match.send(record.move, ply = game.moves.size - 1)
      }
      is GameEvent.ended -> match.finish(event.outcome, game)
      else -> {}
    }
  }
}
