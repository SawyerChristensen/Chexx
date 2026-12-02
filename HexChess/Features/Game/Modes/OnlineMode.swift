import HexChessCore
import HexChessFormats

/// Someone here against someone on another device. The board faces the side played here, and the
/// other side's moves come from the server, through the match.
final class OnlineMode: GameMode {
    let match: OnlineMatch
    let players: Players
    /// The server keeps the game, not this device.
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay

    init(match: OnlineMatch) {
        self.match = match
        players = match.side == .white
            ? Players(white: .person, black: .remote) : Players(white: .remote, black: .person)
    }

    func orientation(in game: Game) -> Side { match.side }

    func opponentMove(in game: Game) async -> Move? {
        await match.move(after: game.moves)
    }

    func stop() {
        match.leave()
    }
}
