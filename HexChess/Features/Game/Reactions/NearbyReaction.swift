import HexChessCore

/// Sends each move made here to the device nearby, and unlocks what a win nearby earns.
@MainActor
struct NearbyReaction: GameReaction {
    let match: NearbyMatch
    let players: Players
    let achievements: any AchievementService

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved(let record):
            // The other side's moves came from their device; only ours go to it.
            if players[record.piece.side] == .person { match.send(game.moves) }
        case .ended(let outcome):
            for achievement in EarnedAchievements.forWinningNearby(outcome, in: game.variant, players: players) {
                achievements.unlock(achievement)
            }
        case .check:
            break
        }
    }
}
