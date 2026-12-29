import HexChessCore
import HexChessFormats

/// A game only looked at, to step through: a finished one opened from its link (`GameReplay`), or
/// one from the player's history (`GameReview`). Nobody here plays either side, so no piece can be
/// picked up, and it is kept nowhere: it has no reactions either (`GameSetup`), so nothing is saved,
/// counted, earned or played aloud. White is at the bottom, as a game is written down, unless it is
/// the player's own and they had Black.
final class ReplayMode: GameMode {
    let players = Players(white: .remote, black: .remote)
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay

    private let bottom: Side

    init(from bottom: Side = .white) {
        self.bottom = bottom
    }

    func orientation(in game: Game) -> Side { bottom }
}
