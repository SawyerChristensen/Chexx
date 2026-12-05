import Foundation
import HexChessCore
import HexChessUI

/// Keeps the Lock Screen's picture of an online game up to date: the board after every move, by
/// either player, and at the end the result. `OnlineMatch` starts it once it knows the opponent's
/// name.
@MainActor
struct LiveActivityReaction: GameReaction {
    let match: OnlineMatch
    let activity: any LiveActivityReporting

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved:
            // The last move is followed by the ending, which shows the board as it left it.
            guard game.outcome == nil else { return }
            activity.update(match.liveGame(game))
        case .check:
            break
        case .ended:
            activity.finish(match.liveGame(game))
        }
    }
}
