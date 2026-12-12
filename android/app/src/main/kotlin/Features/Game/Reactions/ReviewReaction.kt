package com.owlorchard.hexchess

/// Asks for a store review after someone here beats the CPU or another person, online or
/// nearby. Not after pass and play, where there is no telling whose win it was.
data class ReviewReaction(val players: Players, val reviews: ReviewPrompting) : GameReaction {
    override fun handle(event: GameEvent, game: Game) {
        if (event !is GameEvent.ended) return
        val outcome = event.outcome
        val winner = game.variant.winner(of = outcome) ?: return
        if (players[winner] != Players.Player.person || players[winner.opponent] == Players.Player.person) return
        reviews.requestReview(showing = outcome)
    }
}
