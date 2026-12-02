import Foundation
import HexChessCore
import HexChessFormats

/// Keeps the game in its file after every move, and removes the file when the game ends, so that
/// only an unfinished game is offered to resume.
@MainActor
final class SaveReaction: GameReaction {
    private let slot: SaveSlot
    private let opponent: SavedGame.Opponent
    private let saves: SavedGames
    /// The rules the game began under. A game resumed from 1.x keeps 1.x's, so that its earlier
    /// moves are replayed under the rules they were played by.
    private var rulesRevision: Int

    init(slot: SaveSlot, opponent: SavedGame.Opponent, rulesRevision: Int, saves: SavedGames) {
        self.slot = slot
        self.opponent = opponent
        self.rulesRevision = rulesRevision
        self.saves = saves
    }

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved:
            // The first move of a rematch: a new game, under today's rules.
            if game.records.count == 1 { rulesRevision = game.variant.rulesRevision }
            guard game.outcome == nil else { return }
            saves.save(
                SavedGame(
                    variant: game.variant.id, rulesRevision: rulesRevision, moves: game.moves,
                    opponent: opponent, savedAt: Date()),
                to: slot)
        case .check:
            break
        case .ended:
            saves.delete(slot)
        }
    }
}
