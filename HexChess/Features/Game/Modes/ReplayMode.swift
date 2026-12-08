import HexChessCore
import HexChessFormats

/// A finished game opened from its link, to step through (`GameReplay`). Nobody here plays either
/// side, so no piece can be picked up, and it is kept nowhere: it has no reactions either
/// (`GameSetup`), so nothing is saved, counted, earned or played aloud. White is at the bottom, as
/// a game is written down.
final class ReplayMode: GameMode {
    let players = Players(white: .remote, black: .remote)
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay

    func orientation(in game: Game) -> Side { .white }
}
