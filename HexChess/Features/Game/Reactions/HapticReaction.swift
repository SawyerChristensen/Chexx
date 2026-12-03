import HexChessCore
import HexChessUI

/// A tap when a piece someone here moved lands, a buzz for check, and a cheer for a win.
///
/// The buzz for a move the rules refuse comes from the board itself, which is the only thing that
/// knows about it.
@MainActor
struct HapticReaction: GameReaction {
    let players: Players

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved(let record):
            if players[record.piece.side] == .person { HapticManager.playImpact(style: .medium) }
        case .check:
            HapticManager.playNotification(type: .warning)
        case .ended(let outcome):
            if let winner = game.variant.winner(of: outcome), players[winner] == .person {
                HapticManager.playNotification(type: .success)
            }
        }
    }
}
