package com.owlorchard.hexchess

/// Unlocks what a move or an ending earns, and counts wins towards the achievements that span
/// many games. The conditions themselves are `EarnedAchievements`.
data class AchievementReaction(val players: Players, val achievements: AchievementService) : GameReaction {
    override fun handle(event: GameEvent, game: Game) {
        when (event) {
            is GameEvent.moved -> unlock(EarnedAchievements.afterMove(event.record, game, players = players))
            is GameEvent.check -> {}
            is GameEvent.ended -> {
                val outcome = event.outcome
                unlock(EarnedAchievements.atEnd(outcome, game, players = players))
                unlock(EarnedAchievements.forWinning(outcome, game.variant, players = players))
                // Once per game won here, so a win is never counted twice.
                val winner = game.variant.winner(of = outcome)
                if (winner != null && players[winner] == Players.Player.person) {
                    achievements.recordWin(openingKey = EarnedAchievements.openingKey(of = winner, game))
                }
            }
        }
    }

    private fun unlock(earned: List<AchievementID>) {
        for (achievement in earned) achievements.unlock(achievement)
    }
}
