import HexChessCore
import HexChessFormats

/// Two people sharing one device. The board turns to face whoever is to move.
final class PassAndPlayMode: GameMode {
    let players = Players(white: .person, black: .person)
    let saveSlot: SaveSlot? = .passAndPlay
    let savedOpponent = SavedGame.Opponent.passAndPlay
    let recordedOpponent: GameRecord.Opponent? = .passAndPlay
    let actions: [GameAction] = [.undo]

    func orientation(in game: Game) -> Side { game.sideToMove }
}
