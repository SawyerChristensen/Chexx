import HexChessCore

/// Unlocks what a move or an ending earns, and counts wins towards the achievements that span
/// many games. The conditions themselves are `EarnedAchievements`.
@MainActor
struct AchievementReaction: GameReaction {
    let players: Players
    let achievements: any AchievementService

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved(let record):
            unlock(EarnedAchievements.afterMove(record, in: game, players: players))
        case .check:
            break
        case .ended(let outcome):
            unlock(EarnedAchievements.atEnd(outcome, in: game, players: players))
            unlock(EarnedAchievements.forWinning(outcome, in: game.variant, players: players))
            // Once per game won here, so a win is never counted twice.
            if let winner = game.variant.winner(of: outcome), players[winner] == .person {
                achievements.recordWin(openingKey: EarnedAchievements.openingKey(of: winner, in: game))
            }
        }
    }

    private func unlock(_ earned: [AchievementID]) {
        for achievement in earned { achievements.unlock(achievement) }
    }
}
