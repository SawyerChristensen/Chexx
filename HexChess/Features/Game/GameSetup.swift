import HexChessCore
import HexChessFormats

/// How a game screen begins: which mode, and whether it carries on the game kept for that mode.
enum GameSetup: Hashable {
    /// - Parameter resume: carry on the saved game if there is one. Otherwise any saved game is
    ///   thrown away, as starting a new game always has.
    case passAndPlay(resume: Bool)

    /// The game to show, with everything that reacts to it.
    @MainActor
    func makeController(saves: SavedGames = .live) -> GameController {
        switch self {
        case .passAndPlay(let resume):
            let mode = PassAndPlayMode()
            let saved = resume ? saves.load(.passAndPlay, legacyOpponent: .passAndPlay) : nil
            return start(mode, saved, saves)
        }
    }

    @MainActor
    private func start(_ mode: any GameMode, _ saved: SavedGame?, _ saves: SavedGames) -> GameController {
        let variant = Variant.glinski
        var game = Game(variant)
        var rulesRevision = variant.rulesRevision
        if let saved, let resumed = try? saved.game() {
            game = resumed
            rulesRevision = saved.rulesRevision
        }
        // A new game replaces the old. A finished one, which a 1.x save may turn out to be under
        // 2.0's draw rules, is shown but not offered again.
        if let slot = mode.saveSlot, saved == nil || game.outcome != nil {
            saves.delete(slot)
        }
        let reactions = GameReactions.all(for: mode, rulesRevision: rulesRevision, saves: saves)
        return GameController(game: game, mode: mode, reactions: reactions)
    }
}
