package com.owlorchard.hexchess

/// A tap when a piece someone here moved lands, a buzz for check, and a cheer for a win.
///
/// The buzz for a move the rules refuse comes from the board itself, which is the only thing that
/// knows about it.
data class HapticReaction(val players: Players) : GameReaction {
    override fun handle(event: GameEvent, game: Game) {
        when (event) {
            is GameEvent.moved ->
                if (players[event.record.piece.side] == Players.Player.person) {
                    HapticManager.playImpact(style = HapticManager.ImpactStyle.medium)
                }
            is GameEvent.check ->
                HapticManager.playNotification(type = HapticManager.NotificationType.warning)
            is GameEvent.ended -> {
                val winner = game.variant.winner(of = event.outcome)
                if (winner != null && players[winner] == Players.Player.person) {
                    HapticManager.playNotification(type = HapticManager.NotificationType.success)
                }
            }
        }
    }
}
