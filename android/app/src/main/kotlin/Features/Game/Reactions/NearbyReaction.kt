package com.owlorchard.hexchess

/// Sends each move made here to the device nearby (on the iPhone, or on the FaceTime call), and
/// unlocks what a win over Bluetooth earns.
class NearbyReaction(
    val match: NearbyMatch,
    val players: Players,
    val achievements: AchievementService,
) : GameReaction {
    override fun handle(event: GameEvent, game: Game) {
        when (event) {
            is GameEvent.moved -> {
                // The other side's moves came from their device; only ours go to it.
                if (players[event.record.piece.side] == Players.Player.person) match.send(game.moves)
            }
            is GameEvent.ended -> {
                // Close Hexcounters is for Bluetooth: a friend on FaceTime may be anywhere.
                if (match.isSharePlay) return
                for (achievement in EarnedAchievements.forWinningNearby(event.outcome, game.variant, players = players)) {
                    achievements.unlock(achievement)
                }
            }
            else -> {}
        }
    }
}
