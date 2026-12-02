import Foundation
import HexChessCore
import HexChessUI

/// Tells the Lock Screen what the online opponent just did, and takes it away when the game ends.
/// `OnlineMatch` starts it once it knows the opponent's name.
@MainActor
struct LiveActivityReaction: GameReaction {
    let match: OnlineMatch
    let players: Players
    let activity: any LiveActivityReporting

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved(let record):
            guard players[record.piece.side] == .remote else { return }
            activity.update(moveDescription: Self.describe(record, by: opponentName, in: game.variant))
        case .check:
            break
        case .ended:
            activity.end()
        }
    }

    private var opponentName: String {
        match.opponent?.displayName ?? NSLocalizedString("Unknown Player", comment: "")
    }

    /// "Sam moved to f6", or "Sam captured Knight at f6".
    static func describe(_ record: MoveRecord, by name: String, in variant: Variant) -> String {
        let tile = variant.board.name(of: record.move.to)
        if let captured = record.captured, let kind = variant.kind(withID: captured.kind) {
            return String(
                format: NSLocalizedString("%@ captured %@ at %@", comment: "Live Activity move text: {opponent} captured {piece} at {tile}"),
                name, kind.localizedName, tile)
        }
        return String(
            format: NSLocalizedString("%@ moved to %@", comment: "Live Activity move text: {opponent} moved to {tile}"),
            name, tile)
    }
}
